import { timingSafeEqual } from 'node:crypto';
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { conflict, notFound, unauthorized } from '../errors.js';
import { createStorageProvider } from '../storage/provider.js';
import type { AppContext } from '../types.js';

const suggestions = ['pass', 'review', 'block', 'error', 'unknown'] as const;
type Suggestion = (typeof suggestions)[number];

const views = ['pending', 'block', 'review', 'pass', 'taken_down', 'dismissed', 'all'] as const;

const listQuery = z.object({
  view: z.enum(views).optional(),
}).strict();

const idParams = z.object({ id: z.string().uuid() }).strict();

type SceneSummary = {
  scene: string;
  suggestion: string;
  label: string | null;
  score: number | null;
};

export type ParsedCensorCallback = {
  taskId: string;
  inputBucket: string;
  inputKey: string;
  code: number;
  suggestion: Suggestion;
  disabledByQiniu: boolean;
  scenes: SceneSummary[];
};

type RecordRow = {
  id: string;
  inputKey: string;
  suggestion: string;
  disabledByQiniu: boolean;
  scenes: SceneSummary[] | string;
  usages: string[] | null;
  handleStatus: string;
  assetId: string | null;
  ownerId: string | null;
  ownerNickname: string | null;
  ownerPhone: string | null;
  objectKey: string | null;
  mimeType: string | null;
  provider: string | null;
  createdAt: Date | string;
  raw?: unknown;
};

const rank: Record<Suggestion, number> = {
  pass: 1,
  unknown: 2,
  error: 3,
  review: 4,
  block: 5,
};

function asRecord(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === 'object' && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

function text(value: unknown) {
  return typeof value === 'string' ? value : '';
}

function numberValue(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (typeof value === 'string' && value.trim() && Number.isFinite(Number(value))) return Number(value);
  return null;
}

function suggestionOf(value: unknown): Suggestion | null {
  return typeof value === 'string' && suggestions.includes(value as Suggestion)
    ? value as Suggestion
    : null;
}

function worse(current: Suggestion, next: Suggestion): Suggestion {
  return rank[next] > rank[current] ? next : current;
}

function sceneSummaries(result: Record<string, unknown> | null): SceneSummary[] {
  const scenes = asRecord(result?.scenes);
  if (!scenes) return [];
  return Object.entries(scenes).map(([scene, value]) => {
    const body = asRecord(value);
    const detail = asRecord(body?.result);
    const score = numberValue(detail?.score);
    return {
      scene,
      suggestion: text(body?.suggestion),
      label: typeof detail?.label === 'string' ? detail.label : null,
      score,
    };
  });
}

/** 解析七牛增量审核回调。新图片和视频都走 items[0].result.result.suggestion。 */
export function parseCensorCallback(body: unknown): ParsedCensorCallback | null {
  const root = asRecord(body);
  if (!root) return null;
  const taskId = text(root.id).trim();
  const inputKey = text(root.inputKey).trim();
  if (!taskId || !inputKey) return null;
  const code = numberValue(root.code) ?? -1;
  const items = Array.isArray(root.items) ? root.items : [];
  let suggestion: Suggestion = code === 0 ? 'unknown' : 'error';
  let disabledByQiniu = false;
  const scenes: SceneSummary[] = [];
  for (const item of items) {
    const row = asRecord(item);
    const outer = asRecord(row?.result);
    if (outer?.disable === true) disabledByQiniu = true;
    const result = asRecord(outer?.result);
    const next = suggestionOf(result?.suggestion);
    if (next && code === 0) suggestion = worse(suggestion, next);
    scenes.push(...sceneSummaries(result));
  }
  if (code !== 0) suggestion = 'error';
  return {
    taskId,
    inputBucket: text(root.inputBucket),
    inputKey,
    code,
    suggestion,
    disabledByQiniu,
    scenes,
  };
}

function tokenMatches(expected: string, given: string) {
  const left = Buffer.from(expected);
  const right = Buffer.from(given);
  if (left.length === 0 || left.length !== right.length) return false;
  return timingSafeEqual(left, right);
}

function handleFor(suggestion: Suggestion) {
  return suggestion === 'pass' ? 'recorded' : 'pending';
}

function presentScenes(value: SceneSummary[] | string) {
  if (Array.isArray(value)) return value;
  try {
    const parsed = JSON.parse(value) as unknown;
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

function present(row: RecordRow, previewUrl: string | null) {
  return {
    id: row.id,
    inputKey: row.inputKey,
    suggestion: row.suggestion,
    disabledByQiniu: row.disabledByQiniu,
    scenes: presentScenes(row.scenes),
    usages: row.usages ?? [],
    handleStatus: row.handleStatus,
    assetId: row.assetId,
    ownerId: row.ownerId,
    ownerNickname: row.ownerNickname,
    ownerPhone: row.ownerPhone,
    previewUrl,
    createdAt: row.createdAt instanceof Date ? row.createdAt.toISOString() : row.createdAt,
  };
}

const listSelect = `
  r.id, r.input_key as "inputKey", r.suggestion,
  r.disabled_by_qiniu as "disabledByQiniu", r.scenes, r.usages,
  r.handle_status as "handleStatus", r.asset_id as "assetId",
  r.owner_id as "ownerId", u.nickname as "ownerNickname", u.phone as "ownerPhone",
  a.object_key as "objectKey", a.mime_type as "mimeType", a.provider,
  r.created_at as "createdAt"`;

async function previewUrl(context: AppContext, row: RecordRow) {
  if (!row.objectKey || !row.mimeType || row.provider !== 'qiniu') return null;
  try {
    const provider = createStorageProvider(context.config);
    if (provider.name !== 'qiniu') return null;
    const signed = await provider.signDownload(row.objectKey, row.mimeType, 'thumb');
    return signed.url;
  } catch {
    return null;
  }
}

async function loadRecord(context: AppContext, id: string) {
  const result = await context.db.query<RecordRow>(
    `select ${listSelect}, r.raw
     from qiniu_censor_records r
     left join users u on u.id = r.owner_id
     left join media_assets a on a.id = r.asset_id
     where r.id = $1`,
    [id],
  );
  return result.rows[0] ?? null;
}

export function registerCensor(
  app: FastifyInstance,
  context: AppContext,
  adminAuth: { preHandler: (request: FastifyRequest, reply: FastifyReply) => Promise<void> },
) {
  if (!app.hasContentTypeParser('text/plain')) {
    app.addContentTypeParser('text/plain', { parseAs: 'string' }, (_request, body, done) => {
      try {
        done(null, JSON.parse(body as string));
      } catch {
        done(null, body);
      }
    });
  }

  app.post('/api/qiniu/censor/callback/:token', {
    bodyLimit: 5 * 1024 * 1024,
    config: { rateLimit: { max: 600, timeWindow: '1 minute' } },
  }, async (request, reply) => {
    const expected = context.config.storage.qiniu.censorCallbackToken;
    const { token } = z.object({ token: z.string().min(1).max(200) }).parse(request.params);
    if (!expected) return reply.code(404).send({ error: { code: 'NOT_FOUND', message: '回调未开启' } });
    if (!tokenMatches(expected, token)) return reply.code(401).send({ error: { code: 'UNAUTHORIZED', message: '回调密钥无效' } });
    const parsed = parseCensorCallback(request.body);
    if (!parsed) {
      request.log.warn('qiniu censor callback ignored because id or inputKey is missing');
      return { ok: true };
    }
    const asset = await context.db.query<{
      id: string;
      ownerId: string;
      avatar: boolean;
      cover: boolean;
      timeline: boolean;
      anniversary: boolean;
    }>(
      `select a.id, a.owner_id as "ownerId",
              exists(select 1 from users u where u.avatar_asset_id = a.id) as avatar,
              exists(select 1 from users u where u.couple_cover_asset_id = a.id) as cover,
              exists(
                select 1 from media_item_assets m
                where m.asset_id = a.id or m.thumbnail_asset_id = a.id
              ) as timeline,
              exists(select 1 from anniversaries n where n.cover_asset_id = a.id) as anniversary
       from media_assets a
       where a.object_key = $1`,
      [parsed.inputKey],
    );
    const matched = asset.rows[0];
    const usages = matched
      ? [
          matched.avatar ? 'avatar' : '',
          matched.cover ? 'couple_cover' : '',
          matched.timeline ? 'timeline' : '',
          matched.anniversary ? 'anniversary' : '',
        ].filter(Boolean)
      : [];
    await context.db.query(
      `insert into qiniu_censor_records(
         qiniu_task_id, input_bucket, input_key, code, suggestion, disabled_by_qiniu,
         scenes, raw, asset_id, owner_id, usages, handle_status
       ) values ($1, $2, $3, $4, $5, $6, $7::jsonb, $8::jsonb, $9, $10, $11, $12)
       on conflict (qiniu_task_id) do update set
         input_bucket = excluded.input_bucket,
         input_key = excluded.input_key,
         code = excluded.code,
         suggestion = excluded.suggestion,
         disabled_by_qiniu = excluded.disabled_by_qiniu,
         scenes = excluded.scenes,
         raw = excluded.raw,
         asset_id = coalesce(qiniu_censor_records.asset_id, excluded.asset_id),
         owner_id = coalesce(qiniu_censor_records.owner_id, excluded.owner_id),
         usages = case
           when cardinality(qiniu_censor_records.usages) = 0 then excluded.usages
           else qiniu_censor_records.usages
         end,
         handle_status = case
           when qiniu_censor_records.handle_status in ('taken_down', 'dismissed')
             then qiniu_censor_records.handle_status
           else excluded.handle_status
         end`,
      [
        parsed.taskId,
        parsed.inputBucket,
        parsed.inputKey,
        parsed.code,
        parsed.suggestion,
        parsed.disabledByQiniu,
        JSON.stringify(parsed.scenes),
        JSON.stringify(request.body ?? {}),
        matched?.id ?? null,
        matched?.ownerId ?? null,
        usages,
        handleFor(parsed.suggestion),
      ],
    );
    return { ok: true };
  });

  app.get('/api/admin/censor-records', adminAuth, async (request) => {
    if (!request.adminUser) throw unauthorized();
    const view = listQuery.parse(request.query).view ?? 'pending';
    const result = await context.db.query<RecordRow>(
      `select ${listSelect}
       from qiniu_censor_records r
       left join users u on u.id = r.owner_id
       left join media_assets a on a.id = r.asset_id
       where case $1
         when 'pending' then r.handle_status = 'pending'
         when 'block' then r.suggestion = 'block'
         when 'review' then r.suggestion = 'review'
         when 'pass' then r.suggestion = 'pass'
         when 'taken_down' then r.handle_status = 'taken_down'
         when 'dismissed' then r.handle_status = 'dismissed'
         else true
       end
       order by r.created_at desc
       limit 200`,
      [view],
    );
    const items = await Promise.all(result.rows.map(async (row) => present(row, await previewUrl(context, row))));
    return { items };
  });

  app.get('/api/admin/censor-records/:id', adminAuth, async (request) => {
    if (!request.adminUser) throw unauthorized();
    const { id } = idParams.parse(request.params);
    const row = await loadRecord(context, id);
    if (!row) throw notFound('审核记录不存在');
    return { ...present(row, await previewUrl(context, row)), raw: row.raw ?? null };
  });

  app.post('/api/admin/censor-records/:id/takedown', adminAuth, async (request) => {
    const admin = request.adminUser;
    if (!admin) throw unauthorized();
    const { id } = idParams.parse(request.params);
    const current = await loadRecord(context, id);
    if (!current) throw notFound('审核记录不存在');
    if (!current.assetId) throw conflict('CENSOR_UNMATCHED', '这张图没有对上系统里的文件，不能下架');
    if (current.handleStatus === 'taken_down') {
      return present(current, await previewUrl(context, current));
    }
    await context.db.transaction(async (client) => {
      await client.query(
        `update media_assets set status = 'deleted' where id = $1 and status <> 'deleted'`,
        [current.assetId],
      );
      await client.query(`update users set avatar_asset_id = null where avatar_asset_id = $1`, [current.assetId]);
      await client.query(
        `update users set couple_cover_asset_id = null where couple_cover_asset_id = $1`,
        [current.assetId],
      );
      await client.query(`update anniversaries set cover_asset_id = null where cover_asset_id = $1`, [current.assetId]);
      await client.query(
        `update qiniu_censor_records
         set handle_status = 'taken_down', handled_at = now(), handled_by = $2
         where id = $1`,
        [id, admin.id],
      );
      await client.query(
        `insert into admin_audit_logs(admin_user_id, action, target_type, target_id, summary)
         values ($1, 'censor.takedown', 'censor_record', $2, $3)`,
        [admin.id, id, `下架 ${current.inputKey}`.slice(0, 200)],
      );
    });
    const saved = await loadRecord(context, id);
    if (!saved) throw notFound('审核记录不存在');
    return present(saved, await previewUrl(context, saved));
  });

  app.post('/api/admin/censor-records/:id/dismiss', adminAuth, async (request) => {
    const admin = request.adminUser;
    if (!admin) throw unauthorized();
    const { id } = idParams.parse(request.params);
    const current = await loadRecord(context, id);
    if (!current) throw notFound('审核记录不存在');
    if (current.handleStatus === 'taken_down') {
      throw conflict('CENSOR_ALREADY_DOWN', '已经下架的图片不能再标成误报');
    }
    if (current.handleStatus !== 'dismissed') {
      await context.db.query(
        `update qiniu_censor_records
         set handle_status = 'dismissed', handled_at = now(), handled_by = $2
         where id = $1 and handle_status <> 'taken_down'`,
        [id, admin.id],
      );
      await context.db.query(
        `insert into admin_audit_logs(admin_user_id, action, target_type, target_id, summary)
         values ($1, 'censor.dismiss', 'censor_record', $2, $3)`,
        [admin.id, id, `误报 ${current.inputKey}`.slice(0, 200)],
      );
    }
    const saved = await loadRecord(context, id);
    if (!saved) throw notFound('审核记录不存在');
    return present(saved, await previewUrl(context, saved));
  });
}
