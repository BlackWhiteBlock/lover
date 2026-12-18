import { createCipheriv, createDecipheriv, createHash, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
import path from 'node:path';
import type { SendSmsRequest, SendSmsResponse } from '@alicloud/dysmsapi20170525';
import type { $OpenApiUtil } from '@alicloud/openapi-core';
import bcrypt from 'bcryptjs';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import jwt, { type SignOptions } from 'jsonwebtoken';
import type { PoolClient } from 'pg';
import { z } from 'zod';
import type { AppContext, AuthHandler, AuthUser, AccessClaims } from '../types.js';
import { AppError, badRequest, conflict, forbidden, unauthorized } from '../errors.js';
import { personalSpaceId } from './spaces.js';
import { presentUserAvatar } from './userAvatar.js';
import { resolveLegalLinks } from './legal-links.js';
import { REVIEW_PARTNER_PHONE, REVIEW_SOLO_PHONE, canonicalPhone, isReviewCode, isReviewPhone } from '../review-account.js';
import { reviewBypassActive } from '../review-login.js';

const require = createRequire(import.meta.url);
const legalDir = path.resolve(process.cwd(), 'legal');

type SmsClient = {
  sendSms(request: SendSmsRequest): Promise<SendSmsResponse>;
};

type PnvsClient = {
  getMobile(request: { accessToken?: string }): Promise<{
    body?: {
      code?: string;
      message?: string;
      getMobileResultDTO?: { mobile?: string };
    };
  }>;
};

const phoneSchema = z.string().trim().transform(normalizePhone).refine(
  (phone) => /^1[3-9]\d{9}$/.test(phone),
  '请输入有效的中国大陆手机号',
);
const sendSchema = z.object({ phone: phoneSchema }).strict();
const loginSchema = z.object({
  phone: phoneSchema,
  code: z.string().regex(/^\d{6}$/),
  nickname: z.string().trim().min(1).max(30).optional(),
}).strict();
const pnvsSdkInfoSchema = z.object({
  platform: z.enum(['android', 'harmony', 'ios']),
}).strict();
const pnvsLoginSchema = z.object({
  loginToken: z.string().trim().min(8).max(2048),
  nickname: z.string().trim().min(1).max(30).optional(),
}).strict();
const refreshSchema = z.object({ refreshToken: z.string().min(1) }).strict();
/** 并发刷新共用同一次换发结果的时间。超过后旧刷新令牌才失效。 */
const REFRESH_REPLAY_SECONDS = 60;
const patchMeSchema = z.object({
  avatarAssetId: z.string().uuid().optional(),
  coupleCoverAssetId: z.string().uuid().nullable().optional(),
  clearCoupleCover: z.boolean().optional(),
}).strict().refine(
  (value) => value.avatarAssetId !== undefined
    || value.coupleCoverAssetId !== undefined
    || value.clearCoupleCover === true,
  '至少提供一个更新字段',
);
const avatarMime = new Set(['image/jpeg', 'image/png', 'image/webp', 'image/heic']);

type MeProfileRow = AuthUser & {
  avatarAssetId: string | null;
  coupleCoverAssetId: string | null;
  createdAt?: Date | string | null;
};

function presentCreatedAt(value: Date | string | null | undefined): string | null {
  if (value == null) return null;
  if (value instanceof Date) return value.toISOString();
  const text = String(value).trim();
  return text || null;
}

async function presentMeUser(context: AppContext, profile: MeProfileRow, viewerUserId: string) {
  const {
    avatarAssetId: _avatarAssetId,
    coupleCoverAssetId: _coverAssetId,
    createdAt,
    ...rest
  } = profile;
  const [avatarUrl, coupleCoverUrl] = await Promise.all([
    presentUserAvatar(context, profile, viewerUserId),
    presentUserAvatar(
      context,
      { avatarUrl: null, avatarAssetId: profile.coupleCoverAssetId },
      viewerUserId,
    ),
  ]);
  return { ...rest, avatarUrl, coupleCoverUrl, createdAt: presentCreatedAt(createdAt) };
}

async function assertPersonalImageAsset(
  context: AppContext,
  userId: string,
  assetId: string,
  label: string,
) {
  const spaceId = await personalSpaceId(context, userId);
  const asset = await context.db.query<{ id: string; mime_type: string }>(
    `select id, mime_type from media_assets
     where id = $1 and space_id = $2 and status = 'ready'`,
    [assetId, spaceId],
  );
  const row = asset.rows[0];
  if (!row) throw forbidden(`${label}资产不存在或无权使用`);
  if (!avatarMime.has(row.mime_type)) {
    throw badRequest('INVALID_AVATAR_TYPE', `${label}仅支持图片`);
  }
}

function reviewRateLimit(max: number, timeWindow: string) {
  return { max, timeWindow };
}

const SMS_LOCK_FAILURES = 5;

async function assertSmsNotLocked(db: AppContext['db'], phone: string) {
  const guard = await db.query<{ lockedUntil: Date | string | null }>(
    `select locked_until as "lockedUntil" from sms_login_guards where phone = $1`,
    [phone],
  );
  const until = guard.rows[0]?.lockedUntil;
  if (until && new Date(until).getTime() > Date.now()) {
    throw unauthorized('验证码尝试次数过多，请 15 分钟后再试');
  }
}

async function recordSmsFailure(db: AppContext['db'], phone: string) {
  await db.query(
    `insert into sms_login_guards(phone, failures, locked_until, updated_at)
     values ($1, 1, null, now())
     on conflict (phone) do update set
       failures = case
         when sms_login_guards.locked_until is not null and sms_login_guards.locked_until <= now() then 1
         else sms_login_guards.failures + 1
       end,
       locked_until = case
         when sms_login_guards.locked_until is not null and sms_login_guards.locked_until <= now() then null
         when sms_login_guards.failures + 1 >= $2 then now() + interval '15 minutes'
         else null
       end,
       updated_at = now()`,
    [phone, SMS_LOCK_FAILURES],
  );
}

async function clearSmsFailures(db: AppContext['db'], phone: string) {
  await db.query(`delete from sms_login_guards where phone = $1`, [phone]);
}

function normalizePhone(value: string) {
  return value.replace(/[\s-]/g, '').replace(/^\+?86/, '');
}

function tokenHash(token: string) {
  return createHash('sha256').update(token).digest('hex');
}

function replayKey(secret: string) {
  return createHash('sha256').update(secret).digest();
}

/** 宽限期内要原样交回同一次换发的刷新令牌，库里只存密文。 */
function sealReplay(token: string, secret: string) {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', replayKey(secret), iv);
  const encrypted = Buffer.concat([cipher.update(token, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return `${iv.toString('base64url')}.${tag.toString('base64url')}.${encrypted.toString('base64url')}`;
}

function openReplay(payload: string, secret: string) {
  const [iv, tag, encrypted] = payload.split('.');
  if (!iv || !tag || !encrypted) return null;
  try {
    const decipher = createDecipheriv('aes-256-gcm', replayKey(secret), Buffer.from(iv, 'base64url'));
    decipher.setAuthTag(Buffer.from(tag, 'base64url'));
    return Buffer.concat([
      decipher.update(Buffer.from(encrypted, 'base64url')),
      decipher.final(),
    ]).toString('utf8');
  } catch {
    return null;
  }
}

export function registerAuth(app: FastifyInstance, context: AppContext) {
  const { db, config } = context;

  app.get('/legal/privacy', async (_request, reply) => {
    const html = await readFile(path.join(legalDir, 'privacy.html'), 'utf8');
    return reply.type('text/html; charset=utf-8').send(html);
  });
  app.get('/legal/terms', async (_request, reply) => {
    const html = await readFile(path.join(legalDir, 'terms.html'), 'utf8');
    return reply.type('text/html; charset=utf-8').send(html);
  });

  app.get('/api/auth/pnvs/sdk-info', {
    config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
  }, async (request) => {
    const query = pnvsSdkInfoSchema.parse(request.query);
    const secretInfo = query.platform === 'android'
      ? config.pnvs.androidSdkSecret
      : query.platform === 'harmony'
        ? config.pnvs.harmonySdkSecret
        : config.pnvs.iosSdkSecret;
    const enabled = Boolean(config.pnvs.enabled && secretInfo);
    const legal = await resolveLegalLinks(context);
    return {
      enabled,
      platform: query.platform,
      secretInfo: enabled ? secretInfo : '',
      privacyUrl: legal.privacyUrl,
      termsUrl: legal.termsUrl,
    };
  });

  app.post('/api/auth/pnvs/login', {
    config: { rateLimit: { max: 20, timeWindow: '10 minutes' } },
  }, async (request, reply) => {
    if (!config.pnvs.enabled) {
      throw badRequest('PNVS_DISABLED', '本机号登录暂未开启，请使用短信验证码');
    }
    if (!config.sms.aliyun.accessKeyId || !config.sms.aliyun.accessKeySecret) {
      throw badRequest('PNVS_MISCONFIGURED', '号码认证服务未正确配置');
    }
    const input = pnvsLoginSchema.parse(request.body);
    const phone = await fetchMobileFromPnvs(context, input.loginToken);
    const result = await issueAuthSession(context, phone, input.nickname);
    return reply.code(result.isNewUser ? 201 : 200).send(result);
  });

  app.post('/api/auth/sms/send', {
    config: {
      rateLimit: config.sms.provider === 'dev'
        ? false
        : reviewRateLimit(5, '10 minutes'),
    },
  }, async (request) => {
    const { phone } = sendSchema.parse(request.body);
    // 审核开关打开时不发短信。审核人员直接填写固定验证码。
    if (await reviewBypassActive(db, phone)) return { ok: true, cooldownSeconds: 0 };
    // 开发/测试短信模式不限流、不冷却，避免联调反复取码被拦住
    if (config.sms.provider !== 'dev') {
      const recent = await db.query(
        `select 1 from sms_codes where phone = $1 and created_at > now() - make_interval(secs => $2) limit 1`,
        [phone, config.sms.cooldownSeconds],
      );
      if (recent.rowCount) throw new AppError(429, 'SMS_RATE_LIMITED', '验证码发送过于频繁');
    }
    const code = config.sms.provider === 'dev'
      ? config.sms.devCode
      : String(randomInt(100000, 1_000_000));
    await db.query(
      `insert into sms_codes(phone, code_hash, expires_at)
       values ($1, $2, now() + make_interval(secs => $3))`,
      [phone, await bcrypt.hash(code, 10), config.sms.codeTtlSeconds],
    );
    await sendSms(context, phone, code);
    return {
      ok: true,
      cooldownSeconds: config.sms.provider === 'dev' ? 0 : config.sms.cooldownSeconds,
      ...(config.sms.provider === 'dev' ? { devCode: code } : {}),
    };
  });

  app.post('/api/auth/sms/login', {
    config: { rateLimit: reviewRateLimit(10, '10 minutes') },
  }, async (request, reply) => {
    const input = loginSchema.parse(request.body);
    // 固定验证码可重复使用，不消耗短信记录，也不要求先点发送。开关关闭后按普通验证码处理。
    if (await reviewBypassActive(db, input.phone) && isReviewCode(input.phone, input.code)) {
      const result = await issueAuthSession(context, input.phone, input.nickname);
      return reply.code(result.isNewUser ? 201 : 200).send(result);
    }
    await assertSmsNotLocked(db, input.phone);
    const matches = await db.query<{ id: string; code_hash: string }>(
      `select id, code_hash from sms_codes
       where phone = $1 and consumed_at is null and expires_at > now()
       order by created_at desc limit 5`,
      [input.phone],
    );
    let codeId: string | null = null;
    for (const row of matches.rows) {
      if (await bcrypt.compare(input.code, row.code_hash)) {
        codeId = row.id;
        break;
      }
    }
    if (!codeId) {
      await recordSmsFailure(db, input.phone);
      throw unauthorized('验证码错误或已过期');
    }
    await clearSmsFailures(db, input.phone);

    const result = await db.transaction(async (client) => {
      const consumed = await client.query(
        `update sms_codes set consumed_at = now()
         where id = $1 and consumed_at is null returning id`,
        [codeId],
      );
      if (!consumed.rowCount) throw unauthorized('验证码已使用');
      return issueAuthSessionWithClient(context, client, input.phone, input.nickname);
    });
    return reply.code(result.isNewUser ? 201 : 200).send(result);
  });

  app.post('/api/auth/refresh', {
    config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
  }, async (request) => {
    const { refreshToken } = refreshSchema.parse(request.body);
    let claims: jwt.JwtPayload;
    try {
      claims = jwt.verify(refreshToken, config.jwt.refreshSecret) as jwt.JwtPayload;
    } catch {
      request.log.warn({ reason: 'jwt' }, 'refresh rejected');
      throw unauthorized('刷新令牌无效或已过期');
    }
    if (claims.type !== 'refresh' || typeof claims.sub !== 'string' || typeof claims.sid !== 'string') {
      throw unauthorized('刷新令牌无效');
    }
    const banned = await db.query<{ disabledAt: Date | string | null }>(
      `select disabled_at as "disabledAt" from users where id = $1`,
      [claims.sub],
    );
    if (banned.rows[0]?.disabledAt) {
      await db.query(
        `update auth_sessions set revoked_at = now()
         where user_id = $1 and revoked_at is null`,
        [claims.sub],
      );
      throw forbidden('账号已停用');
    }
    const nextRefresh = signRefresh(context, claims.sub, claims.sid);
    const oldHash = tokenHash(refreshToken);
    // 使用中续期：每次刷新成功，会话再延长一个刷新周期。连续 30 天没有任何请求才会过期。
    const rotated = await db.query(
      `update auth_sessions
       set previous_refresh_token_hash = refresh_token_hash,
           refresh_token_hash = $4,
           refresh_token_replay = $6,
           refresh_rotated_at = now(),
           last_used_at = now(),
           expires_at = now() + make_interval(days => $5)
       where id = $1 and user_id = $2 and refresh_token_hash = $3
         and revoked_at is null and expires_at > now()
       returning id`,
      [
        claims.sid,
        claims.sub,
        oldHash,
        tokenHash(nextRefresh),
        context.config.jwt.refreshTtlDays,
        sealReplay(nextRefresh, config.jwt.refreshSecret),
      ],
    );
    if (rotated.rowCount) return tokens(context, claims.sub, claims.sid, nextRefresh);
    // 切页面会同时发出多条请求。刚换发的旧令牌在短时间内取回同一次的新令牌，不把会话判失效。
    const replay = await db.query<{ refreshToken: string }>(
      `update auth_sessions
       set last_used_at = now(),
           expires_at = now() + make_interval(days => $4)
       where id = $1 and user_id = $2
         and previous_refresh_token_hash = $3
         and revoked_at is null and expires_at > now()
         and refresh_rotated_at > now() - make_interval(secs => $5)
         and refresh_token_replay is not null
       returning refresh_token_replay as "refreshToken"`,
      [claims.sid, claims.sub, oldHash, context.config.jwt.refreshTtlDays, REFRESH_REPLAY_SECONDS],
    );
    const replayToken = replay.rows[0]?.refreshToken
      ? openReplay(replay.rows[0].refreshToken, config.jwt.refreshSecret)
      : null;
    if (!replayToken) {
      request.log.warn(
        { reason: replay.rows[0]?.refreshToken ? 'replay_decrypt' : 'no_session' },
        'refresh rejected',
      );
      throw unauthorized('会话已失效');
    }
    return tokens(context, claims.sub, claims.sid, replayToken);
  });

  app.post('/api/auth/logout', { preHandler: createAuthHandler(context) }, async (request) => {
    await db.query(`update auth_sessions set revoked_at = now() where id = $1`, [request.sessionId]);
    return { ok: true };
  });

  app.get('/api/me', { preHandler: createAuthHandler(context) }, async (request) => {
    const user = await db.query<MeProfileRow>(
      `select id, phone, nickname, avatar_url as "avatarUrl",
              avatar_asset_id as "avatarAssetId",
              couple_cover_asset_id as "coupleCoverAssetId",
              gender, birthday::text as birthday,
              profile_completed as "profileCompleted",
              personal_space_id as "personalSpaceId",
              created_at as "createdAt"
       from users where id = $1`,
      [request.user.id],
    );
    const link = await db.query<{ lover_space_id: string }>(
      `select lover_space_id from couple_links
       where status = 'active' and (user_a_id = $1 or user_b_id = $1)`,
      [request.user.id],
    );
    const profile = user.rows[0]!;
    return {
      user: await presentMeUser(context, profile, request.user.id),
      personalSpaceId: profile.personalSpaceId ?? null,
      loverSpaceId: link.rows[0]?.lover_space_id ?? null,
      activeSpaceId: link.rows[0]?.lover_space_id ?? profile.personalSpaceId ?? null,
      profileCompleted: Boolean(profile.profileCompleted),
      linked: Boolean(link.rowCount),
    };
  });

  // Harmony 部分 SDK 无法可靠发送 PATCH，客户端会回退 POST；两端方法共用同一处理。
  const patchMeHandler = async (request: FastifyRequest) => {
    const input = patchMeSchema.parse(request.body);
    if (input.avatarAssetId !== undefined) {
      await assertPersonalImageAsset(context, request.user.id, input.avatarAssetId, '头像');
    }
    const clearCover = input.clearCoupleCover === true || input.coupleCoverAssetId === null;
    if (input.coupleCoverAssetId) {
      await assertPersonalImageAsset(context, request.user.id, input.coupleCoverAssetId, '情侣头像');
    }

    const updated = await db.query<MeProfileRow>(
      `update users set
         avatar_asset_id = coalesce($2::uuid, avatar_asset_id),
         couple_cover_asset_id = case
           when $4::boolean then null
           when $3::uuid is not null then $3::uuid
           else couple_cover_asset_id
         end,
         updated_at = now()
       where id = $1
       returning id, phone, nickname, avatar_url as "avatarUrl",
                 avatar_asset_id as "avatarAssetId",
                 couple_cover_asset_id as "coupleCoverAssetId",
                 gender, birthday::text as birthday,
                 profile_completed as "profileCompleted",
                 personal_space_id as "personalSpaceId",
                 created_at as "createdAt"`,
      [
        request.user.id,
        input.avatarAssetId ?? null,
        clearCover ? null : (input.coupleCoverAssetId ?? null),
        clearCover,
      ],
    );
    const profile = updated.rows[0]!;
    return { user: await presentMeUser(context, profile, request.user.id) };
  };
  const meAuth = { preHandler: createAuthHandler(context) };
  app.patch('/api/me', meAuth, patchMeHandler);
  app.post('/api/me', meAuth, patchMeHandler);

  const smsCodeSchema = z.string().regex(/^\d{6}$/);
  const currentPhoneCodeSchema = z.object({ code: smsCodeSchema }).strict();
  const changePhoneSchema = z.object({
    phone: phoneSchema,
    code: smsCodeSchema,
    proof: z.string().min(1),
  }).strict();
  /** 旧号验证通过后的短时凭证。过期后必须重新验证当前手机号。 */
  const PHONE_CHANGE_PROOF_TTL = '10m';

  function phoneReserved(phone: string) {
    const normalized = canonicalPhone(phone);
    return isReviewPhone(phone)
      || normalized === REVIEW_PARTNER_PHONE
      || normalized === REVIEW_SOLO_PHONE;
  }

  function assertCurrentPhoneCanChange(currentPhone: string) {
    if (phoneReserved(currentPhone)) throw badRequest('PHONE_RESERVED', '这个号码不能更换');
  }

  async function assertPhoneCanChange(userId: string, currentPhone: string, nextPhone: string) {
    assertCurrentPhoneCanChange(currentPhone);
    if (phoneReserved(nextPhone)) throw badRequest('PHONE_RESERVED', '这个号码不能更换');
    if (currentPhone === nextPhone) throw badRequest('PHONE_UNCHANGED', '这就是当前手机号');
    const taken = await db.query(
      `select 1 from users where phone = $1 and id <> $2 limit 1`,
      [nextPhone, userId],
    );
    if (taken.rowCount) throw conflict('PHONE_TAKEN', '这个手机号已经注册');
  }

  function readPhoneChangeProof(token: string, userId: string, currentPhone: string) {
    let claims: jwt.JwtPayload & { phone?: string };
    try {
      claims = jwt.verify(token, config.jwt.accessSecret) as jwt.JwtPayload & { phone?: string };
    } catch {
      throw badRequest('PHONE_PROOF_INVALID', '请先验证当前手机号');
    }
    if (claims.type !== 'phone_change' || claims.sub !== userId || claims.phone !== currentPhone) {
      throw badRequest('PHONE_PROOF_INVALID', '请先验证当前手机号');
    }
  }

  async function issueSmsCode(phone: string) {
    if (config.sms.provider !== 'dev') {
      const recent = await db.query(
        `select 1 from sms_codes where phone = $1 and created_at > now() - make_interval(secs => $2) limit 1`,
        [phone, config.sms.cooldownSeconds],
      );
      if (recent.rowCount) throw new AppError(429, 'SMS_RATE_LIMITED', '验证码发送过于频繁');
    }
    const code = config.sms.provider === 'dev'
      ? config.sms.devCode
      : String(randomInt(100000, 1_000_000));
    await db.query(
      `insert into sms_codes(phone, code_hash, expires_at)
       values ($1, $2, now() + make_interval(secs => $3))`,
      [phone, await bcrypt.hash(code, 10), config.sms.codeTtlSeconds],
    );
    await sendSms(context, phone, code);
    return {
      ok: true,
      cooldownSeconds: config.sms.provider === 'dev' ? 0 : config.sms.cooldownSeconds,
      ...(config.sms.provider === 'dev' ? { devCode: code } : {}),
    };
  }

  async function matchSmsCode(phone: string, code: string) {
    const matches = await db.query<{ id: string; code_hash: string }>(
      `select id, code_hash from sms_codes
       where phone = $1 and consumed_at is null and expires_at > now()
       order by created_at desc limit 5`,
      [phone],
    );
    for (const row of matches.rows) {
      if (await bcrypt.compare(code, row.code_hash)) return row.id;
    }
    return null;
  }

  const phoneSmsLimit = {
    ...meAuth,
    config: {
      rateLimit: config.sms.provider === 'dev' ? false as const : reviewRateLimit(5, '10 minutes'),
    },
  };

  app.post('/api/account/phone/current/code', phoneSmsLimit, async (request) => {
    const phone = request.user.phone;
    assertCurrentPhoneCanChange(phone);
    return issueSmsCode(phone);
  });

  app.post('/api/account/phone/current', meAuth, async (request) => {
    const { code } = currentPhoneCodeSchema.parse(request.body);
    const phone = request.user.phone;
    assertCurrentPhoneCanChange(phone);
    await assertSmsNotLocked(db, phone);
    const codeId = await matchSmsCode(phone, code);
    if (!codeId) {
      await recordSmsFailure(db, phone);
      throw unauthorized('验证码错误或已过期');
    }
    await clearSmsFailures(db, phone);
    const consumed = await db.query(
      `update sms_codes set consumed_at = now()
       where id = $1 and consumed_at is null returning id`,
      [codeId],
    );
    if (!consumed.rowCount) throw unauthorized('验证码已使用');
    const proof = jwt.sign(
      { type: 'phone_change', sub: request.user.id, phone },
      config.jwt.accessSecret,
      { expiresIn: PHONE_CHANGE_PROOF_TTL },
    );
    return { proof };
  });

  app.post('/api/account/phone/code', phoneSmsLimit, async (request) => {
    const { phone, proof } = changePhoneSchema.omit({ code: true }).parse(request.body);
    readPhoneChangeProof(proof, request.user.id, request.user.phone);
    await assertPhoneCanChange(request.user.id, request.user.phone, phone);
    return issueSmsCode(phone);
  });

  app.post('/api/account/phone', meAuth, async (request) => {
    const input = changePhoneSchema.parse(request.body);
    readPhoneChangeProof(input.proof, request.user.id, request.user.phone);
    await assertPhoneCanChange(request.user.id, request.user.phone, input.phone);
    await assertSmsNotLocked(db, input.phone);
    const codeId = await matchSmsCode(input.phone, input.code);
    if (!codeId) {
      await recordSmsFailure(db, input.phone);
      throw unauthorized('验证码错误或已过期');
    }
    await clearSmsFailures(db, input.phone);
    const updated = await db.transaction(async (client) => {
      const consumed = await client.query(
        `update sms_codes set consumed_at = now()
         where id = $1 and consumed_at is null returning id`,
        [codeId],
      );
      if (!consumed.rowCount) throw unauthorized('验证码已使用');
      const stillTaken = await client.query(
        `select 1 from users where phone = $1 and id <> $2 limit 1`,
        [input.phone, request.user.id],
      );
      if (stillTaken.rowCount) throw conflict('PHONE_TAKEN', '这个手机号已经注册');
      const row = await client.query<MeProfileRow>(
        `update users set phone = $2, updated_at = now()
         where id = $1 and phone = $3
         returning id, phone, nickname, avatar_url as "avatarUrl",
                   avatar_asset_id as "avatarAssetId",
                   couple_cover_asset_id as "coupleCoverAssetId",
                   gender, birthday::text as birthday,
                   profile_completed as "profileCompleted",
                   personal_space_id as "personalSpaceId",
                   created_at as "createdAt"`,
        [request.user.id, input.phone, request.user.phone],
      );
      if (!row.rowCount) throw badRequest('PHONE_PROOF_INVALID', '请先验证当前手机号');
      return row.rows[0]!;
    });
    return { user: await presentMeUser(context, updated, request.user.id) };
  });
}

export function createAuthHandler(context: AppContext): AuthHandler {
  return async (request) => {
    const header = request.headers.authorization;
    if (!header?.startsWith('Bearer ')) throw unauthorized();
    let claims: AccessClaims;
    try {
      claims = jwt.verify(header.slice(7), context.config.jwt.accessSecret) as AccessClaims;
    } catch {
      throw unauthorized('访问令牌无效或已过期');
    }
    if (claims.type !== 'access' || !claims.sub || !claims.sid) throw unauthorized();
    const result = await context.db.query<AuthUser>(
      `select u.id, u.phone, u.nickname, u.avatar_url as "avatarUrl",
              u.gender, u.birthday::text as birthday,
              u.profile_completed as "profileCompleted",
              u.personal_space_id as "personalSpaceId"
       from users u join auth_sessions s on s.user_id = u.id
       where u.id = $1 and s.id = $2 and s.revoked_at is null and s.expires_at > now()
         and u.disabled_at is null`,
      [claims.sub, claims.sid],
    );
    if (!result.rowCount) throw unauthorized('会话已失效');
    request.user = result.rows[0]!;
    request.sessionId = claims.sid;
  };
}

async function issueAuthSession(
  context: AppContext,
  phone: string,
  nickname?: string,
) {
  return context.db.transaction(async (client) =>
    issueAuthSessionWithClient(context, client, phone, nickname));
}

async function issueAuthSessionWithClient(
  context: AppContext,
  client: PoolClient,
  phone: string,
  nickname?: string,
) {
  let userResult = await client.query<AuthUser & { disabledAt: Date | string | null }>(
    `select id, phone, nickname, avatar_url as "avatarUrl",
            gender, birthday::text as birthday,
            profile_completed as "profileCompleted",
            personal_space_id as "personalSpaceId",
            created_at as "createdAt",
            disabled_at as "disabledAt"
     from users where phone = $1`,
    [phone],
  );
  const isNewUser = !userResult.rowCount;
  if (isNewUser) {
    userResult = await client.query<AuthUser & { disabledAt: Date | string | null }>(
      `insert into users(phone, nickname) values ($1, $2)
       returning id, phone, nickname, avatar_url as "avatarUrl",
                 gender, birthday::text as birthday,
                 profile_completed as "profileCompleted",
                 personal_space_id as "personalSpaceId",
                 created_at as "createdAt",
                 disabled_at as "disabledAt"`,
      [phone, nickname ?? `用户${phone.slice(-4)}`],
    );
  }
  const loaded = userResult.rows[0]!;
  if (loaded.disabledAt) throw forbidden('账号已停用');
  const { disabledAt: _disabledAt, ...user } = loaded;
  // 单端登录：新登录立即作废该用户其它未过期会话，旧设备下次请求会 401。
  await client.query(
    `update auth_sessions
     set revoked_at = now()
     where user_id = $1 and revoked_at is null`,
    [user.id],
  );
  const sessionId = randomUUID();
  const refreshToken = signRefresh(context, user.id, sessionId);
  await client.query(
    `insert into auth_sessions(id, user_id, refresh_token_hash, expires_at)
     values ($1, $2, $3, now() + make_interval(days => $4))`,
    [sessionId, user.id, tokenHash(refreshToken), context.config.jwt.refreshTtlDays],
  );
  return {
    user: { ...user, createdAt: presentCreatedAt(user.createdAt as Date | string | null | undefined) },
    isNewUser,
    ...tokens(context, user.id, sessionId, refreshToken),
  };
}

async function fetchMobileFromPnvs(context: AppContext, loginToken: string): Promise<string> {
  const DypnsMod = require('@alicloud/dypnsapi20170525') as {
    default?: new (config: $OpenApiUtil.Config) => PnvsClient;
    GetMobileRequest: new (opts: { accessToken?: string }) => { accessToken?: string };
  };
  const Client = DypnsMod.default
    ?? (DypnsMod as unknown as new (config: $OpenApiUtil.Config) => PnvsClient);
  const { $OpenApiUtil } = require('@alicloud/openapi-core') as typeof import('@alicloud/openapi-core');
  const client = new Client(
    new $OpenApiUtil.Config({
      accessKeyId: context.config.sms.aliyun.accessKeyId,
      accessKeySecret: context.config.sms.aliyun.accessKeySecret,
      endpoint: 'dypnsapi.aliyuncs.com',
    }),
  );
  const request = new DypnsMod.GetMobileRequest({ accessToken: loginToken });
  let response: Awaited<ReturnType<PnvsClient['getMobile']>>;
  try {
    response = await client.getMobile(request);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    throw unauthorized(`本机号取号失败：${message}`);
  }
  const body = response.body;
  if (!body || body.code !== 'OK') {
    throw unauthorized(body?.message || '本机号取号失败，请改用短信验证码');
  }
  const mobile = body.getMobileResultDTO?.mobile?.trim() ?? '';
  const phone = normalizePhone(mobile);
  if (!/^1[3-9]\d{9}$/.test(phone)) {
    throw unauthorized('取号结果无效，请改用短信验证码');
  }
  return phone;
}

function tokens(context: AppContext, userId: string, sessionId: string, refreshToken: string) {
  const accessToken = jwt.sign(
    { sub: userId, sid: sessionId, type: 'access' },
    context.config.jwt.accessSecret,
    { expiresIn: context.config.jwt.accessTtl as SignOptions['expiresIn'] },
  );
  return {
    accessToken,
    refreshToken,
    tokenType: 'Bearer',
    expiresIn: context.config.jwt.accessTtl,
  };
}

function signRefresh(context: AppContext, userId: string, sessionId: string) {
  return jwt.sign(
    { sub: userId, sid: sessionId, type: 'refresh' },
    context.config.jwt.refreshSecret,
    { expiresIn: `${context.config.jwt.refreshTtlDays}d` },
  );
}

async function sendSms(context: AppContext, phone: string, code: string) {
  if (context.config.sms.provider === 'dev') {
    console.info(`[SMS dev] ${phone}: ${code}`);
    return;
  }
  // Loaded only in production SMS mode; must pass a real SendSmsRequest (plain object has no .validate).
  const DysmsapiMod = require('@alicloud/dysmsapi20170525') as {
    default?: new (config: $OpenApiUtil.Config) => SmsClient;
    SendSmsRequest: new (opts: {
      phoneNumbers?: string;
      signName?: string;
      templateCode?: string;
      templateParam?: string;
    }) => SendSmsRequest;
  };
  const Client = DysmsapiMod.default ?? (DysmsapiMod as unknown as new (config: $OpenApiUtil.Config) => SmsClient);
  const { $OpenApiUtil } = require('@alicloud/openapi-core') as typeof import('@alicloud/openapi-core');
  const client = new Client(
    new $OpenApiUtil.Config({
      accessKeyId: context.config.sms.aliyun.accessKeyId,
      accessKeySecret: context.config.sms.aliyun.accessKeySecret,
      endpoint: 'dysmsapi.aliyuncs.com',
    }),
  );
  const request = new DysmsapiMod.SendSmsRequest({
    phoneNumbers: phone,
    signName: context.config.sms.aliyun.signName,
    templateCode: context.config.sms.aliyun.templateCode,
    templateParam: JSON.stringify({ code }),
  });
  const response = await client.sendSms(request);
  if (response.body?.code !== 'OK') throw new Error(response.body?.message ?? '短信发送失败');
}
