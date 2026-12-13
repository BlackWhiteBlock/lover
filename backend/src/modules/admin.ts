import { createHash, randomBytes } from 'node:crypto';
import bcrypt from 'bcryptjs';
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { PoolClient } from 'pg';
import { z } from 'zod';
import { lovingDays, userCalendarDate } from '../domain.js';
import { badRequest, conflict, notFound, unauthorized } from '../errors.js';
import { hasOutingCityArea, listOutingCities } from '../outing-cities.js';
import { geocodePlaceAddress } from '../tianditu.js';
import { putStoredObject, saveOutingPlaceImage, signOutingPlaceImage } from '../outing-place-image.js';
import { buildPlaceImportTemplate, confirmPlaceImport, previewPlaceImport } from '../outing-place-import.js';
import { createStorageProvider } from '../storage/provider.js';
import { registerAppReleases } from './app-releases.js';
import { registerCensor } from './censor.js';
import { registerFeedback } from './feedback.js';
import { registerLegalLinks } from './legal-links.js';
import { registerReviewLoginAdmin } from './review-login-admin.js';
import type { AppContext } from '../types.js';

const SESSION_DAYS = 7;

const loginSchema = z.object({
  username: z.string().trim().min(1).max(40),
  password: z.string().min(1).max(200),
});

const pageSchema = z.object({
  q: z.string().trim().max(40).optional(),
  limit: z.coerce.number().int().min(1).max(100).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

const userListSchema = pageSchema.extend({
  status: z.enum(['all', 'active', 'disabled']).default('all'),
  linked: z.enum(['all', 'yes', 'no']).default('all'),
});

const linkQuerySchema = pageSchema.extend({
  status: z.enum(['active', 'ended']).default('active'),
});

const bindQuerySchema = pageSchema.extend({
  status: z.enum(['pending', 'accepted', 'rejected', 'cancelled', 'expired']).default('pending'),
});

const outingQuerySchema = pageSchema.extend({
  status: z.enum(['pending', 'accepted', 'declined', 'cancelled']).optional(),
});

const uuidParams = z.object({ id: z.string().uuid() }).strict();
const quoteParams = z.object({ id: z.coerce.number().int().positive() }).strict();

const placeSchema = z.object({
  city: z.string().trim().min(1).max(40),
  name: z.string().trim().min(1).max(80),
  blurb: z.string().trim().min(1).max(160),
  note: z.string().trim().max(1000).default(''),
  area: z.string().trim().min(1).max(80),
  address: z.string().trim().max(160).default(''),
  category: z.string().trim().min(1).max(40),
  sortOrder: z.number().int().min(0).max(10000),
  active: z.boolean(),
}).strict();

const categorySchema = z.object({
  name: z.string().trim().min(1).max(40),
  sortOrder: z.number().int().min(0).max(10000),
  active: z.boolean(),
}).strict();

async function readImportZip(request: FastifyRequest) {
  const part = await request.file({ limits: { fileSize: 200 * 1024 * 1024 } });
  if (!part) throw badRequest('FILE_REQUIRED', '请上传 zip 压缩包');
  const body = await part.toBuffer();
  if (part.file.truncated || body.length > 200 * 1024 * 1024) {
    throw badRequest('ZIP_TOO_LARGE', '压缩包不能超过 200MB');
  }
  if (body.length < 4 || body[0] !== 0x50 || body[1] !== 0x4b) {
    throw badRequest('ZIP_REQUIRED', '请上传 zip 压缩包');
  }
  return body;
}

async function parsePlace(db: AppContext['db'], body: unknown) {
  const input = placeSchema.parse(body);
  if (!(await hasOutingCityArea(db, input.city, input.area))) {
    throw badRequest('UNKNOWN_AREA', '请从列表中选择城市和区域');
  }
  const known = await db.query(
    `select 1 from outing_place_categories where name = $1`,
    [input.category],
  );
  if (!known.rowCount) throw badRequest('UNKNOWN_CATEGORY', '请从列表中选择景点类型');
  return input;
}

type StoredPlacePoint = {
  city: string;
  area: string;
  address: string;
  latitude: number | null;
  longitude: number | null;
};

async function pointForPlace(
  context: AppContext,
  input: { city: string; area: string; address: string },
  current: StoredPlacePoint | null,
) {
  const address = input.address.trim();
  if (!address) return { latitude: null, longitude: null };
  const kept = current
    && current.city === input.city
    && current.area === input.area
    && current.address === address
    && current.latitude != null
    && current.longitude != null;
  if (kept) return { latitude: current.latitude, longitude: current.longitude };
  const located = await geocodePlaceAddress(context.config, input.city, input.area, address).catch(() => null);
  return located ?? { latitude: null, longitude: null };
}

const quoteSchema = z.object({
  body: z.string().trim().min(1).max(500),
  author: z.string().trim().max(80).nullable().optional(),
  audience: z.enum(['couple', 'solo', 'both']),
  sortOrder: z.number().int().min(0).max(10000),
  active: z.boolean(),
}).strict();

type AdminIdentity = {
  id: string;
  username: string;
  displayName: string;
};

declare module 'fastify' {
  interface FastifyRequest {
    adminUser?: AdminIdentity;
  }
}

function tokenHash(token: string) {
  return createHash('sha256').update(token).digest('hex');
}

function iso(value: Date | string | null | undefined) {
  if (!value) return null;
  return value instanceof Date ? value.toISOString() : value;
}

function isForeignKey(error: unknown) {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === '23503';
}

function isUnique(error: unknown) {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === '23505';
}

function likeTerm(value: string | undefined) {
  const trimmed = value?.trim();
  if (!trimmed) return null;
  return `%${trimmed}%`;
}

function safeLovingDays(togetherDate: string | null, today: string) {
  if (!togetherDate || !/^\d{4}-\d{2}-\d{2}$/.test(togetherDate)) return null;
  try {
    return lovingDays(togetherDate, today);
  } catch {
    return null;
  }
}

const userFilterSql = `
  ($1::text is null or u.phone ilike $1 or u.nickname ilike $1)
  and (
    $2::text = 'all'
    or ($2 = 'active' and u.disabled_at is null)
    or ($2 = 'disabled' and u.disabled_at is not null)
  )
  and (
    $3::text = 'all'
    or ($3 = 'yes' and exists (
      select 1 from couple_links active_link
      where active_link.status = 'active'
        and (active_link.user_a_id = u.id or active_link.user_b_id = u.id)
    ))
    or ($3 = 'no' and not exists (
      select 1 from couple_links active_link
      where active_link.status = 'active'
        and (active_link.user_a_id = u.id or active_link.user_b_id = u.id)
    ))
  )`;

async function writeAudit(
  client: AppContext['db'] | PoolClient,
  adminId: string,
  action: string,
  targetType: string,
  targetId: string,
  summary: string,
) {
  await (client as AppContext['db']).query(
    `insert into admin_audit_logs(admin_user_id, action, target_type, target_id, summary)
     values ($1, $2, $3, $4, $5)`,
    [adminId, action, targetType, targetId, summary.slice(0, 200)],
  );
}

export async function ensureBootstrapAdmin(context: AppContext) {
  const { username, password, displayName } = context.config.admin;
  if (!username || !password) return;
  const existing = await context.db.query<{ count: string }>(
    `select count(*)::text as count from admin_users`,
  );
  if (Number(existing.rows[0]?.count ?? 0) > 0) return;
  await context.db.query(
    `insert into admin_users(username, password_hash, display_name)
     values ($1, $2, $3)`,
    [username, await bcrypt.hash(password, 10), displayName.slice(0, 40)],
  );
}

function createAdminAuth(context: AppContext) {
  return async (request: FastifyRequest, _reply: FastifyReply) => {
    const header = request.headers.authorization;
    if (!header?.startsWith('Bearer ')) throw unauthorized();
    const token = header.slice(7).trim();
    if (!token || token.split('.').length === 3) {
      // App 访问令牌是 JWT。后台令牌是不透明随机串，直接拒绝。
      throw unauthorized();
    }
    const result = await context.db.query<AdminIdentity>(
      `select a.id, a.username, a.display_name as "displayName"
       from admin_sessions s
       join admin_users a on a.id = s.admin_user_id
       where s.token_hash = $1
         and s.revoked_at is null
         and s.expires_at > now()
         and a.disabled_at is null`,
      [tokenHash(token)],
    );
    if (!result.rowCount) throw unauthorized('请重新登录');
    request.adminUser = result.rows[0];
    // 使用中顺延。一小时内不重复写，避免每个页面请求都更新同一行。
    await context.db.query(
      `update admin_sessions
       set expires_at = now() + make_interval(days => $2)
       where token_hash = $1
         and revoked_at is null
         and expires_at > now()
         and expires_at < now() + make_interval(days => $2) - interval '1 hour'`,
      [tokenHash(token), SESSION_DAYS],
    );
  };
}

function requireAdmin(request: FastifyRequest): AdminIdentity {
  if (!request.adminUser) throw unauthorized();
  return request.adminUser;
}

export async function registerAdmin(app: FastifyInstance, context: AppContext) {
  await ensureBootstrapAdmin(context);
  const { db } = context;
  const auth = { preHandler: createAdminAuth(context) };

  app.post('/api/admin/auth/login', {
    config: { rateLimit: { max: 10, timeWindow: '10 minutes' } },
  }, async (request) => {
    const input = loginSchema.parse(request.body);
    const found = await db.query<{
      id: string;
      username: string;
      displayName: string;
      passwordHash: string;
      disabledAt: Date | null;
    }>(
      `select id, username, display_name as "displayName",
              password_hash as "passwordHash", disabled_at as "disabledAt"
       from admin_users where username = $1`,
      [input.username],
    );
    const admin = found.rows[0];
    const passwordOk = admin
      ? await bcrypt.compare(input.password, admin.passwordHash)
      : false;
    if (!admin || admin.disabledAt || !passwordOk) throw unauthorized('用户名或密码错误');
    const token = randomBytes(32).toString('hex');
    await db.query(
      `insert into admin_sessions(admin_user_id, token_hash, expires_at)
       values ($1, $2, now() + make_interval(days => $3))`,
      [admin.id, tokenHash(token), SESSION_DAYS],
    );
    return {
      accessToken: token,
      tokenType: 'Bearer',
      expiresIn: SESSION_DAYS * 24 * 60 * 60,
      admin: { id: admin.id, username: admin.username, displayName: admin.displayName },
    };
  });

  app.post('/api/admin/auth/logout', auth, async (request) => {
    const header = request.headers.authorization ?? '';
    const token = header.slice(7).trim();
    await db.query(
      `update admin_sessions set revoked_at = now()
       where token_hash = $1 and revoked_at is null`,
      [tokenHash(token)],
    );
    return { ok: true };
  });

  app.get('/api/admin/me', auth, async (request) => {
    return { admin: requireAdmin(request) };
  });

  app.get('/api/admin/dashboard', auth, async () => {
    const result = await db.query<{
      userCount: number;
      newUserCount: number;
      activeCoupleCount: number;
      pendingBindCount: number;
      pendingOutingCount: number;
      mediaCount: number;
      letterCount: number;
    }>(
      `select
         (select count(*)::int from users) as "userCount",
         (select count(*)::int from users
           where (created_at at time zone 'Asia/Shanghai')::date
               = (now() at time zone 'Asia/Shanghai')::date) as "newUserCount",
         (select count(*)::int from couple_links where status = 'active') as "activeCoupleCount",
         (select count(*)::int from couple_bind_requests where status = 'pending') as "pendingBindCount",
         (select count(*)::int from outing_invites where status = 'pending') as "pendingOutingCount",
         (select count(*)::int from media_items) as "mediaCount",
         (select count(*)::int from letters) as "letterCount"`,
    );
    return result.rows[0];
  });

  app.get('/api/admin/users', auth, async (request) => {
    const query = userListSchema.parse(request.query);
    const term = likeTerm(query.q);
    const filter = [term, query.status, query.linked];
    const rows = await db.query(
      `select u.id, u.phone, u.nickname, u.gender,
              u.birthday::text as birthday,
              u.profile_completed as "profileCompleted",
              u.created_at as "createdAt",
              u.disabled_at as "disabledAt",
              (select max(coalesce(s.last_used_at, s.created_at))
                 from auth_sessions s where s.user_id = u.id) as "lastSeenAt",
              (l.id is not null) as linked,
              case when l.id is null then null
                   when l.user_a_id = u.id then pb.nickname
                   else pa.nickname end as "partnerNickname"
       from users u
       left join couple_links l
         on l.status = 'active' and (l.user_a_id = u.id or l.user_b_id = u.id)
       left join users pa on pa.id = l.user_a_id
       left join users pb on pb.id = l.user_b_id
       where ${userFilterSql}
       order by u.created_at desc
       limit $4 offset $5`,
      [...filter, query.limit, query.offset],
    );
    const total = await db.query<{ count: number }>(
      `select count(*)::int as count from users u where ${userFilterSql}`,
      filter,
    );
    return {
      items: rows.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        disabledAt: iso(row.disabledAt),
        lastSeenAt: iso(row.lastSeenAt),
      })),
      total: total.rows[0]?.count ?? 0,
    };
  });

  app.get('/api/admin/users/:id', auth, async (request) => {
    const { id } = uuidParams.parse(request.params);
    const user = await db.query<{
      id: string;
      phone: string;
      nickname: string;
      gender: string | null;
      birthday: string | null;
      profileCompleted: boolean;
      hasAvatar: boolean;
      hasCoupleCover: boolean;
      createdAt: Date;
      updatedAt: Date;
      disabledAt: Date | null;
    }>(
      `select id, phone, nickname, gender, birthday::text as birthday,
              profile_completed as "profileCompleted",
              (avatar_asset_id is not null) as "hasAvatar",
              (couple_cover_asset_id is not null) as "hasCoupleCover",
              created_at as "createdAt", updated_at as "updatedAt",
              disabled_at as "disabledAt"
       from users where id = $1`,
      [id],
    );
    const profile = user.rows[0];
    if (!profile) throw notFound('用户不存在');
    const link = await db.query<{
      id: string;
      togetherDate: string | null;
      partnerId: string;
      partnerPhone: string;
      partnerNickname: string;
      partnerDisabledAt: Date | null;
      createdAt: Date;
    }>(
      `select l.id, l.together_date::text as "togetherDate", l.created_at as "createdAt",
              p.id as "partnerId", p.phone as "partnerPhone", p.nickname as "partnerNickname",
              p.disabled_at as "partnerDisabledAt"
       from couple_links l
       join users p on p.id = case when l.user_a_id = $1 then l.user_b_id else l.user_a_id end
       where l.status = 'active' and (l.user_a_id = $1 or l.user_b_id = $1)`,
      [id],
    );
    const couple = link.rows[0] ?? null;
    const binds = await db.query(
      `select r.id, r.status, r.created_at as "createdAt",
              r.expires_at as "expiresAt", r.resolved_at as "resolvedAt",
              r.requester_id = $1 as "outgoing",
              ru.phone as "requesterPhone", ru.nickname as "requesterNickname",
              tu.phone as "targetPhone", tu.nickname as "targetNickname"
       from couple_bind_requests r
       join users ru on ru.id = r.requester_id
       join users tu on tu.id = r.target_user_id
       where r.requester_id = $1 or r.target_user_id = $1
       order by r.created_at desc
       limit 20`,
      [id],
    );
    const unbindings = await db.query(
      `select ur.id, ur.status, ur.created_at as "createdAt", ur.resolved_at as "resolvedAt",
              (ur.requested_by = $1) as "requestedByUser"
       from unbinding_requests ur
       join users u on u.id = $1
       left join couple_links l
         on l.status = 'active' and (l.user_a_id = u.id or l.user_b_id = u.id)
       where ur.space_id = u.personal_space_id or ur.space_id = l.lover_space_id
       order by ur.created_at desc
       limit 20`,
      [id],
    );
    const counts = await db.query<{
      media: number;
      outingMedia: number;
      letters: number;
      capsules: number;
      anniversaries: number;
    }>(
      `select
         (select count(*)::int from media_items m
           where m.uploader_id = u.id
              or m.space_id = u.personal_space_id
              or m.space_id = l.lover_space_id) as media,
         (select count(*)::int from media_items m
           where m.origin = 'outing'
             and (m.uploader_id = u.id or m.space_id = l.lover_space_id)) as "outingMedia",
         (select count(*)::int from letters lt
           where lt.sender_id = u.id
              or lt.space_id = u.personal_space_id
              or lt.space_id = l.lover_space_id) as letters,
         (select count(*)::int from letters lt
           where lt.type = 'capsule'
             and (lt.sender_id = u.id
               or lt.space_id = u.personal_space_id
               or lt.space_id = l.lover_space_id)) as capsules,
         (select count(*)::int from anniversaries a
           where a.created_by = u.id
              or a.space_id = u.personal_space_id
              or a.space_id = l.lover_space_id) as anniversaries
       from users u
       left join couple_links l
         on l.status = 'active' and (l.user_a_id = u.id or l.user_b_id = u.id)
       where u.id = $1`,
      [id],
    );
    const anniversaries = await db.query(
      `select a.title, a.date::text as "anniversaryDate", a.type, a.ownership
       from anniversaries a
       join users u on u.id = $1
       left join couple_links l
         on l.status = 'active' and (l.user_a_id = u.id or l.user_b_id = u.id)
       where a.created_by = u.id
          or a.space_id = u.personal_space_id
          or a.space_id = l.lover_space_id
       order by a.date desc
       limit 30`,
      [id],
    );
    const outingSummary = await db.query<{
      pending: number;
      accepted: number;
      declined: number;
      cancelled: number;
    }>(
      `select
         count(*) filter (where status = 'pending')::int as pending,
         count(*) filter (where status = 'accepted')::int as accepted,
         count(*) filter (where status = 'declined')::int as declined,
         count(*) filter (where status = 'cancelled')::int as cancelled
       from outing_invites
       where initiator_id = $1 or recipient_id = $1`,
      [id],
    );
    const outings = await db.query(
      `select i.id, i.status, i.created_at as "createdAt", i.resolved_at as "resolvedAt",
              i.meet_at as "meetAt", p.name as "placeName",
              case when i.initiator_id = $1 then 'initiator' else 'recipient' end as role
       from outing_invites i
       join outing_places p on p.id = i.place_id
       where i.initiator_id = $1 or i.recipient_id = $1
       order by i.created_at desc
       limit 20`,
      [id],
    );
    const sessions = await db.query<{ total: number; active: number; lastSeenAt: Date | null }>(
      `select count(*)::int as total,
              count(*) filter (where revoked_at is null and expires_at > now())::int as active,
              max(coalesce(last_used_at, created_at)) as "lastSeenAt"
       from auth_sessions
       where user_id = $1`,
      [id],
    );
    const audits = await db.query(
      `select l.action, l.summary, l.created_at as "createdAt", a.display_name as "adminName"
       from admin_audit_logs l
       join admin_users a on a.id = l.admin_user_id
       where l.target_type = 'user' and l.target_id = $1
       order by l.created_at desc
       limit 20`,
      [id],
    );
    const today = userCalendarDate();
    const count = counts.rows[0] ?? {
      media: 0, outingMedia: 0, letters: 0, capsules: 0, anniversaries: 0,
    };
    const session = sessions.rows[0] ?? { total: 0, active: 0, lastSeenAt: null };
    const outingCount = outingSummary.rows[0] ?? {
      pending: 0, accepted: 0, declined: 0, cancelled: 0,
    };
    return {
      user: {
        id: profile.id,
        phone: profile.phone,
        nickname: profile.nickname,
        gender: profile.gender,
        birthday: profile.birthday,
        profileCompleted: profile.profileCompleted,
        hasAvatar: profile.hasAvatar,
        hasCoupleCover: profile.hasCoupleCover,
        createdAt: iso(profile.createdAt),
        updatedAt: iso(profile.updatedAt),
        disabledAt: iso(profile.disabledAt),
      },
      activity: {
        lastSeenAt: iso(session.lastSeenAt),
        activeSessions: session.active ?? 0,
        sessionCount: session.total ?? 0,
      },
      couple: couple
        ? {
          id: couple.id,
          togetherDate: couple.togetherDate,
          lovingDays: safeLovingDays(couple.togetherDate, today),
          partnerId: couple.partnerId,
          partnerPhone: couple.partnerPhone,
          partnerNickname: couple.partnerNickname,
          partnerDisabled: couple.partnerDisabledAt != null,
          createdAt: iso(couple.createdAt),
        }
        : null,
      binds: binds.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        expiresAt: iso(row.expiresAt),
        resolvedAt: iso(row.resolvedAt),
      })),
      unbindings: unbindings.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        resolvedAt: iso(row.resolvedAt),
      })),
      content: {
        media: count.media ?? 0,
        outingMedia: count.outingMedia ?? 0,
        letters: count.letters ?? 0,
        capsules: count.capsules ?? 0,
        anniversaries: count.anniversaries ?? 0,
      },
      anniversaries: anniversaries.rows,
      outings: {
        ...outingCount,
        recent: outings.rows.map((row) => ({
          ...row,
          createdAt: iso(row.createdAt),
          resolvedAt: iso(row.resolvedAt),
          meetAt: iso(row.meetAt),
        })),
      },
      audits: audits.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
      })),
    };
  });

  app.post('/api/admin/users/:id/disable', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    await setUserDisabled(db, admin.id, id, true);
    return { ok: true };
  });

  app.post('/api/admin/users/:id/enable', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    await setUserDisabled(db, admin.id, id, false);
    return { ok: true };
  });

  app.get('/api/admin/couple-links', auth, async (request) => {
    const query = linkQuerySchema.parse(request.query);
    const rows = await db.query(
      `select l.id, l.status, l.together_date::text as "togetherDate",
              l.created_at as "createdAt", l.ended_at as "endedAt",
              ua.phone as "userAPhone", ua.nickname as "userANickname",
              ub.phone as "userBPhone", ub.nickname as "userBNickname"
       from couple_links l
       join users ua on ua.id = l.user_a_id
       join users ub on ub.id = l.user_b_id
       where l.status = $1
       order by l.created_at desc
       limit $2 offset $3`,
      [query.status, query.limit, query.offset],
    );
    const total = await db.query<{ count: number }>(
      `select count(*)::int as count from couple_links where status = $1`,
      [query.status],
    );
    return {
      items: rows.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        endedAt: iso(row.endedAt),
      })),
      total: total.rows[0]?.count ?? 0,
    };
  });

  app.get('/api/admin/couple-binds', auth, async (request) => {
    const query = bindQuerySchema.parse(request.query);
    const rows = await db.query(
      `select r.id, r.status, r.created_at as "createdAt", r.expires_at as "expiresAt",
              ru.phone as "requesterPhone", ru.nickname as "requesterNickname",
              tu.phone as "targetPhone", tu.nickname as "targetNickname"
       from couple_bind_requests r
       join users ru on ru.id = r.requester_id
       join users tu on tu.id = r.target_user_id
       where r.status = $1
       order by r.created_at desc
       limit $2 offset $3`,
      [query.status, query.limit, query.offset],
    );
    const total = await db.query<{ count: number }>(
      `select count(*)::int as count from couple_bind_requests where status = $1`,
      [query.status],
    );
    return {
      items: rows.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        expiresAt: iso(row.expiresAt),
      })),
      total: total.rows[0]?.count ?? 0,
    };
  });

  app.get('/api/admin/outing-cities', auth, async () => {
    return { cities: await listOutingCities(db) };
  });

  app.get('/api/admin/outing-place-categories', auth, async () => {
    const rows = await db.query<{
      id: string;
      name: string;
      sortOrder: number;
      active: boolean;
    }>(
      `select id, name, sort_order as "sortOrder", active
       from outing_place_categories
       order by sort_order asc, name asc`,
    );
    return { items: rows.rows };
  });

  app.post('/api/admin/outing-place-categories', auth, async (request, reply) => {
    const admin = requireAdmin(request);
    const input = categorySchema.parse(request.body);
    try {
      const created = await db.query<{ id: string }>(
        `insert into outing_place_categories(name, sort_order, active)
         values ($1, $2, $3)
         returning id`,
        [input.name, input.sortOrder, input.active],
      );
      const id = created.rows[0]!.id;
      await writeAudit(db, admin.id, 'outing_place_category.create', 'outing_place_category', id, input.name);
      return reply.code(201).send({ id, ...input });
    } catch (error) {
      if (isUnique(error)) throw conflict('CATEGORY_EXISTS', '已有同名类型');
      throw error;
    }
  });

  app.post('/api/admin/outing-place-categories/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    const input = categorySchema.parse(request.body);
    const current = await db.query<{ name: string }>(
      `select name from outing_place_categories where id = $1`,
      [id],
    );
    const previous = current.rows[0]?.name;
    if (!previous) throw notFound('类型不存在');
    try {
      await db.transaction(async (client) => {
        if (previous !== input.name) {
          await client.query(
            `update outing_places set category = $1 where category = $2`,
            [input.name, previous],
          );
        }
        const updated = await client.query(
          `update outing_place_categories
           set name = $2, sort_order = $3, active = $4
           where id = $1`,
          [id, input.name, input.sortOrder, input.active],
        );
        if (!updated.rowCount) throw notFound('类型不存在');
      });
    } catch (error) {
      if (isUnique(error)) throw conflict('CATEGORY_EXISTS', '已有同名类型');
      throw error;
    }
    await writeAudit(db, admin.id, 'outing_place_category.update', 'outing_place_category', id, input.name);
    return { id, ...input };
  });

  app.delete('/api/admin/outing-place-categories/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    const current = await db.query<{ name: string }>(
      `select name from outing_place_categories where id = $1`,
      [id],
    );
    const name = current.rows[0]?.name;
    if (!name) throw notFound('类型不存在');
    const used = await db.query<{ count: number }>(
      `select count(*)::int as count from outing_places where category = $1`,
      [name],
    );
    if ((used.rows[0]?.count ?? 0) > 0) {
      throw conflict('CATEGORY_IN_USE', '已有地点使用该类型，请先改到其他类型');
    }
    await db.query(`delete from outing_place_categories where id = $1`, [id]);
    await writeAudit(db, admin.id, 'outing_place_category.delete', 'outing_place_category', id, name);
    return { ok: true };
  });

  app.get('/api/admin/outing-places', auth, async () => {
    const rows = await db.query<{
      id: string;
      city: string;
      name: string;
      blurb: string;
      note: string;
      area: string;
      address: string;
      category: string;
      latitude: number | null;
      longitude: number | null;
      sortOrder: number;
      active: boolean;
      imageKey: string | null;
      imageMime: string | null;
    }>(
      `select id, city, name, blurb, note, area, address, category, latitude, longitude,
              sort_order as "sortOrder", active,
              image_key as "imageKey", image_mime as "imageMime"
       from outing_places
       order by city asc, sort_order asc, name asc`,
    );
    const items = await Promise.all(rows.rows.map(async (row) => ({
      id: row.id,
      city: row.city,
      name: row.name,
      blurb: row.blurb,
      note: row.note,
      area: row.area,
      address: row.address,
      category: row.category,
      latitude: row.latitude,
      longitude: row.longitude,
      sortOrder: row.sortOrder,
      active: row.active,
      imageUrl: await signOutingPlaceImage(context, row),
    })));
    return { items };
  });

  app.get('/api/admin/outing-places/import-template', auth, async (_request, reply) => {
    const body = await buildPlaceImportTemplate();
    return reply
      .type('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
      .header('Content-Disposition', "attachment; filename*=UTF-8''%E5%9C%B0%E7%82%B9%E5%AF%BC%E5%85%A5%E6%A8%A1%E6%9D%BF.xlsx")
      .send(body);
  });

  app.post('/api/admin/outing-places/import-preview', auth, async (request) => {
    return previewPlaceImport(db, await readImportZip(request));
  });

  app.post('/api/admin/outing-places/import', auth, async (request) => {
    const admin = requireAdmin(request);
    const result = await confirmPlaceImport(
      db,
      await readImportZip(request),
      (objectKey, body, mime) => putStoredObject(context.config, objectKey, body, mime),
      (city, area, address) => geocodePlaceAddress(context.config, city, area, address),
    );
    await writeAudit(
      db,
      admin.id,
      'outing_place.import',
      'outing_place',
      'batch',
      `新增 ${result.summary.created}，跳过 ${result.summary.skip}，失败 ${result.summary.error}，图片失败 ${result.summary.imageFailed}`,
    );
    return result;
  });

  type PlaceImportJobState = {
    createdAt: number;
    done: number;
    error: string | null;
    id: string;
    report: Awaited<ReturnType<typeof confirmPlaceImport>> | null;
    status: 'done' | 'failed' | 'running';
    total: number;
  };
  const importJobs = new Map<string, PlaceImportJobState>();

  app.post('/api/admin/outing-places/import-jobs', auth, async (request) => {
    const admin = requireAdmin(request);
    const cutoff = Date.now() - 60 * 60 * 1000;
    for (const [jobId, job] of importJobs) {
      if (job.createdAt < cutoff) importJobs.delete(jobId);
    }
    const zip = await readImportZip(request);
    const id = randomBytes(16).toString('hex');
    const job: PlaceImportJobState = {
      id,
      status: 'running',
      done: 0,
      total: 0,
      report: null,
      error: null,
      createdAt: Date.now(),
    };
    importJobs.set(id, job);
    void confirmPlaceImport(
      db,
      zip,
      (objectKey, body, mime) => putStoredObject(context.config, objectKey, body, mime),
      (city, area, address) => geocodePlaceAddress(context.config, city, area, address),
      (done, total) => {
        job.done = done;
        job.total = total;
      },
    ).then(async (result) => {
      job.status = 'done';
      job.report = result;
      job.done = result.rows.length;
      job.total = result.rows.length;
      await writeAudit(
        db,
        admin.id,
        'outing_place.import',
        'outing_place',
        'batch',
        `新增 ${result.summary.created}，跳过 ${result.summary.skip}，失败 ${result.summary.error}，图片失败 ${result.summary.imageFailed}`,
      ).catch(() => {});
    }).catch((error: unknown) => {
      job.status = 'failed';
      job.error = error instanceof Error && error.message ? error.message : '导入失败';
    });
    return { id };
  });

  app.get('/api/admin/outing-places/import-jobs/:id', auth, async (request) => {
    requireAdmin(request);
    const { id } = z.object({ id: z.string().regex(/^[a-f0-9]{32}$/) }).parse(request.params);
    const job = importJobs.get(id);
    if (!job) throw notFound('导入任务不存在或已过期');
    return {
      id: job.id,
      status: job.status,
      done: job.done,
      total: job.total,
      error: job.error,
      report: job.status === 'done' ? job.report : null,
    };
  });

  app.post('/api/admin/outing-places', auth, async (request, reply) => {
    const admin = requireAdmin(request);
    const input = await parsePlace(db, request.body);
    const point = await pointForPlace(context, input, null);
    const created = await db.query<{ id: string }>(
      `insert into outing_places(city, name, blurb, note, area, address, category, sort_order, active, latitude, longitude)
       values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
       returning id`,
      [input.city, input.name, input.blurb, input.note, input.area, input.address, input.category, input.sortOrder, input.active, point.latitude, point.longitude],
    );
    const id = created.rows[0]!.id;
    await writeAudit(db, admin.id, 'outing_place.create', 'outing_place', id, input.name);
    return reply.code(201).send({ id, ...input, ...point });
  });

  app.post('/api/admin/outing-places/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    const input = await parsePlace(db, request.body);
    const existing = await db.query<StoredPlacePoint>(
      `select city, area, address, latitude, longitude from outing_places where id = $1`,
      [id],
    );
    const current = existing.rows[0];
    if (!current) throw notFound('地点不存在');
    const point = await pointForPlace(context, input, current);
    const updated = await db.query(
      `update outing_places
       set city = $2, name = $3, blurb = $4, note = $5, area = $6, address = $7, category = $8,
           sort_order = $9, active = $10, latitude = $11, longitude = $12
       where id = $1`,
      [id, input.city, input.name, input.blurb, input.note, input.area, input.address, input.category, input.sortOrder, input.active, point.latitude, point.longitude],
    );
    if (!updated.rowCount) throw notFound('地点不存在');
    await writeAudit(db, admin.id, 'outing_place.update', 'outing_place', id, input.name);
    return { id, ...input, ...point };
  });

  app.post('/api/admin/outing-places/:id/image', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    const imageUrl = await saveOutingPlaceImage(context, id, request);
    if (imageUrl === null) throw notFound('地点不存在');
    await writeAudit(db, admin.id, 'outing_place.image', 'outing_place', id, '更换背景图');
    return { imageUrl };
  });

  app.delete('/api/admin/outing-places/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = uuidParams.parse(request.params);
    const found = await db.query<{ imageKey: string | null }>(
      `select image_key as "imageKey" from outing_places where id = $1`,
      [id],
    );
    const imageKey = found.rows[0]?.imageKey ?? null;
    if (!found.rowCount) throw notFound('地点不存在');
    try {
      const removed = await db.query(`delete from outing_places where id = $1`, [id]);
      if (!removed.rowCount) throw notFound('地点不存在');
    } catch (error) {
      if (isForeignKey(error)) throw conflict('PLACE_IN_USE', '已有邀约使用该地点，请改为下架');
      throw error;
    }
    if (imageKey) {
      await createStorageProvider(context.config).deleteObject(imageKey).catch(() => {});
    }
    await writeAudit(db, admin.id, 'outing_place.delete', 'outing_place', id, '删除地点');
    return { ok: true };
  });

  app.get('/api/admin/outings', auth, async (request) => {
    const query = outingQuerySchema.parse(request.query);
    const rows = await db.query(
      `select i.id, i.status, i.created_at as "createdAt", i.resolved_at as "resolvedAt",
              ua.nickname as "initiatorNickname", ub.nickname as "recipientNickname",
              p.name as "placeName", p.city
       from outing_invites i
       join users ua on ua.id = i.initiator_id
       join users ub on ub.id = i.recipient_id
       join outing_places p on p.id = i.place_id
       where ($1::text is null or i.status = $1)
       order by i.created_at desc
       limit $2 offset $3`,
      [query.status ?? null, query.limit, query.offset],
    );
    const total = await db.query<{ count: number }>(
      `select count(*)::int as count from outing_invites
       where ($1::text is null or status = $1)`,
      [query.status ?? null],
    );
    return {
      items: rows.rows.map((row) => ({
        ...row,
        createdAt: iso(row.createdAt),
        resolvedAt: iso(row.resolvedAt),
      })),
      total: total.rows[0]?.count ?? 0,
    };
  });

  app.get('/api/admin/quotes', auth, async () => {
    const rows = await db.query(
      `select id, body, author, audience, sort_order as "sortOrder", active
       from daily_quotes
       order by audience asc, sort_order asc, id asc`,
    );
    return { items: rows.rows };
  });

  app.post('/api/admin/quotes', auth, async (request, reply) => {
    const admin = requireAdmin(request);
    const input = quoteSchema.parse(request.body);
    const author = input.author?.trim() ? input.author.trim() : null;
    const created = await db.query<{ id: number }>(
      `insert into daily_quotes(body, author, audience, sort_order, active)
       values ($1, $2, $3, $4, $5)
       returning id`,
      [input.body, author, input.audience, input.sortOrder, input.active],
    );
    const id = created.rows[0]!.id;
    await writeAudit(db, admin.id, 'quote.create', 'quote', String(id), input.body.slice(0, 40));
    return reply.code(201).send({ id, ...input, author });
  });

  app.post('/api/admin/quotes/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = quoteParams.parse(request.params);
    const input = quoteSchema.parse(request.body);
    const author = input.author?.trim() ? input.author.trim() : null;
    const updated = await db.query(
      `update daily_quotes
       set body = $2, author = $3, audience = $4, sort_order = $5, active = $6
       where id = $1`,
      [id, input.body, author, input.audience, input.sortOrder, input.active],
    );
    if (!updated.rowCount) throw notFound('每日一句不存在');
    await writeAudit(db, admin.id, 'quote.update', 'quote', String(id), input.body.slice(0, 40));
    return { id, ...input, author };
  });

  app.delete('/api/admin/quotes/:id', auth, async (request) => {
    const admin = requireAdmin(request);
    const { id } = quoteParams.parse(request.params);
    const removed = await db.query(`delete from daily_quotes where id = $1`, [id]);
    if (!removed.rowCount) throw notFound('每日一句不存在');
    await writeAudit(db, admin.id, 'quote.delete', 'quote', String(id), '删除每日一句');
    return { ok: true };
  });

  registerAppReleases(app, context, auth);
  registerLegalLinks(app, context, auth);
  registerReviewLoginAdmin(app, context, auth);
  registerFeedback(app, context, auth);
  registerCensor(app, context, auth);
}

async function setUserDisabled(
  db: AppContext['db'],
  adminId: string,
  userId: string,
  disabled: boolean,
) {
  await db.transaction(async (client) => {
    const found = await client.query<{ disabledAt: Date | null }>(
      `select disabled_at as "disabledAt" from users where id = $1 for update`,
      [userId],
    );
    const row = found.rows[0];
    if (!row) throw notFound('用户不存在');
    if (disabled && row.disabledAt) throw conflict('USER_DISABLED', '用户已停用');
    if (!disabled && !row.disabledAt) throw conflict('USER_ACTIVE', '用户未停用');
    await client.query(
      `update users set disabled_at = $2, updated_at = now() where id = $1`,
      [userId, disabled ? new Date() : null],
    );
    if (disabled) {
      await client.query(
        `update auth_sessions set revoked_at = now()
         where user_id = $1 and revoked_at is null`,
        [userId],
      );
    }
    await writeAudit(
      client,
      adminId,
      disabled ? 'user.disable' : 'user.enable',
      'user',
      userId,
      disabled ? '封禁用户' : '解封用户',
    );
  });
}
