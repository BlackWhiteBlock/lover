import { randomBytes } from 'node:crypto';
import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import qiniu from 'qiniu';
import { z } from 'zod';
import { badRequest, conflict, notFound, unauthorized } from '../errors.js';
import { createStorageProvider } from '../storage/provider.js';
import type { AppContext } from '../types.js';

/** 七牛上单独存放安装包的目录。对象键都是 app-releases/文件名，不再套子目录。 */
export const APP_RELEASE_FOLDER = 'app-releases';

const MAX_PACKAGE_BYTES = 200 * 1024 * 1024;
const UPLOAD_EXPIRES_SECONDS = 60 * 60;

const platforms = ['android', 'harmony', 'ios'] as const;
type Platform = (typeof platforms)[number];

const packageKeyPattern = /^app-releases\/(android|harmony)-[a-f0-9]{32}\.(apk|hap)$/;

const checkQuery = z.object({
  platform: z.enum(platforms),
  versionCode: z.coerce.number().int().min(0).max(2_000_000_000),
}).strict();

const grantSchema = z.object({
  platform: z.enum(['android', 'harmony']),
  fileName: z.string().trim().min(1).max(120),
  sizeBytes: z.number().int().positive().max(MAX_PACKAGE_BYTES),
}).strict();

const createSchema = z.object({
  platform: z.enum(platforms),
  versionName: z.string().trim().min(1).max(20),
  versionCode: z.number().int().positive().max(2_000_000_000),
  notes: z.string().trim().max(2000).default(''),
  force: z.boolean().default(false),
  storeUrl: z.string().trim().max(300).default(''),
  objectKey: z.string().trim().max(200).default(''),
  fileName: z.string().trim().max(120).default(''),
  sha256: z.string().trim().toLowerCase().default(''),
  publish: z.boolean().default(false),
}).strict();

const updateSchema = z.object({
  notes: z.string().trim().max(2000).optional(),
  force: z.boolean().optional(),
  storeUrl: z.string().trim().max(300).optional(),
}).strict();

const idParams = z.object({ id: z.string().uuid() }).strict();

type ReleaseRow = {
  id: string;
  platform: Platform;
  versionName: string;
  versionCode: number;
  notes: string;
  force: boolean;
  storeUrl: string;
  objectKey: string | null;
  fileName: string;
  fileSize: string | number;
  sha256: string;
  status: 'draft' | 'published' | 'archived';
  publishedAt: Date | string | null;
  createdAt: Date | string | null;
};

const releaseSelect = `id, platform, version_name as "versionName", version_code as "versionCode",
  notes, force_update as force, store_url as "storeUrl", object_key as "objectKey",
  file_name as "fileName", file_size as "fileSize", file_sha256 as sha256, status,
  published_at as "publishedAt", created_at as "createdAt"`;

export function releasePackageKey(platform: 'android' | 'harmony') {
  const ext = platform === 'harmony' ? 'hap' : 'apk';
  return `${APP_RELEASE_FOLDER}/${platform}-${randomBytes(16).toString('hex')}.${ext}`;
}

export function isReleasePackageKey(objectKey: string, platform: 'android' | 'harmony') {
  const matched = packageKeyPattern.exec(objectKey);
  if (!matched || matched[1] !== platform) return false;
  return platform === 'harmony' ? objectKey.endsWith('.hap') : objectKey.endsWith('.apk');
}

function httpsUrl(value: string) {
  return value.length === 0 || /^https:\/\/\S+$/.test(value);
}

function adminId(request: FastifyRequest) {
  const admin = request.adminUser;
  if (!admin) throw unauthorized();
  return admin.id;
}

function iso(value: Date | string | null | undefined) {
  if (!value) return null;
  return value instanceof Date ? value.toISOString() : value;
}

function present(row: ReleaseRow) {
  return {
    id: row.id,
    platform: row.platform,
    versionName: row.versionName,
    versionCode: row.versionCode,
    notes: row.notes,
    force: row.force,
    storeUrl: row.storeUrl,
    fileName: row.fileName,
    fileSize: Number(row.fileSize) || 0,
    sha256: row.sha256,
    status: row.status,
    publishedAt: iso(row.publishedAt),
    createdAt: iso(row.createdAt),
  };
}

async function presentSaved(context: AppContext, row: ReleaseRow) {
  const downloadUrl = row.objectKey ? await signedDownload(context, row.objectKey) : '';
  return { ...present(row), downloadUrl };
}

async function writeAudit(context: AppContext, admin: string, action: string, id: string, summary: string) {
  await context.db.query(
    `insert into admin_audit_logs(admin_user_id, action, target_type, target_id, summary)
     values ($1, $2, 'app_release', $3, $4)`,
    [admin, action, id, summary.slice(0, 200)],
  );
}

function packageGrant(context: AppContext, objectKey: string) {
  const { config } = context;
  if (config.storage.provider !== 'qiniu') {
    throw badRequest('QINIU_REQUIRED', '安装包直接上传到七牛云，当前存储不是七牛');
  }
  const mac = new qiniu.auth.digest.Mac(
    config.storage.qiniu.accessKey,
    config.storage.qiniu.secretKey,
  );
  const policy = new qiniu.rs.PutPolicy({
    scope: `${config.storage.qiniu.bucket}:${objectKey}`,
    expires: UPLOAD_EXPIRES_SECONDS,
    insertOnly: 1,
    forceSaveKey: true,
    saveKey: objectKey,
    fsizeMin: 1,
    fsizeLimit: MAX_PACKAGE_BYTES,
    returnBody: JSON.stringify({
      key: '$(key)',
      hash: '$(etag)',
      size: '$(fsize)',
    }),
  });
  return {
    provider: 'qiniu' as const,
    folder: APP_RELEASE_FOLDER,
    uploadToken: policy.uploadToken(mac),
    uploadUrl: config.storage.qiniu.uploadUrl,
    objectKey,
    expiresIn: UPLOAD_EXPIRES_SECONDS,
  };
}

async function signedDownload(context: AppContext, objectKey: string) {
  const provider = createStorageProvider(context.config);
  if (provider.name !== 'qiniu') return '';
  const signed = await provider.signDownload(objectKey, 'application/octet-stream', 'original');
  return signed.url;
}

async function publishedRelease(context: AppContext, platform: Platform) {
  const result = await context.db.query<ReleaseRow>(
    `select ${releaseSelect} from app_releases where platform = $1 and status = 'published'`,
    [platform],
  );
  return result.rows[0] ?? null;
}

async function requireRelease(context: AppContext, id: string) {
  const result = await context.db.query<ReleaseRow>(
    `select ${releaseSelect} from app_releases where id = $1`,
    [id],
  );
  const row = result.rows[0];
  if (!row) throw notFound('版本不存在');
  return row;
}

function assertStoreUrl(platform: Platform, storeUrl: string) {
  if (!httpsUrl(storeUrl)) throw badRequest('STORE_URL_INVALID', '更新链接需要以 https:// 开头');
  if (platform === 'ios' && storeUrl.length === 0) {
    throw badRequest('STORE_URL_REQUIRED', 'iOS 请填写 App Store 或 TestFlight 链接');
  }
}

async function assertPackage(context: AppContext, platform: 'android' | 'harmony', objectKey: string, sha256: string) {
  if (!isReleasePackageKey(objectKey, platform)) {
    throw badRequest('PACKAGE_KEY_INVALID', '安装包必须在七牛的 app-releases 目录里');
  }
  if (!/^[a-f0-9]{64}$/.test(sha256)) throw badRequest('SHA256_REQUIRED', '安装包校验值无效');
  const provider = createStorageProvider(context.config);
  let stat;
  try {
    stat = await provider.statObject(objectKey);
  } catch {
    throw badRequest('PACKAGE_MISSING', '在七牛的 app-releases 目录里没有找到这个安装包');
  }
  if (stat.sizeBytes <= 0 || stat.sizeBytes > MAX_PACKAGE_BYTES) {
    throw badRequest('PACKAGE_SIZE_INVALID', '安装包不能超过 200MB');
  }
  return stat.sizeBytes;
}

async function publishRelease(context: AppContext, admin: string, id: string) {
  const current = await requireRelease(context, id);
  if (current.status === 'published') return current;
  if (current.status !== 'draft') throw conflict('RELEASE_ARCHIVED', '已下线的版本不能再发布');
  assertStoreUrl(current.platform, current.storeUrl);
  if (current.platform !== 'ios' && !current.objectKey) {
    throw badRequest('PACKAGE_REQUIRED', '请先把安装包上传到七牛');
  }
  await context.db.transaction(async (client) => {
    await client.query(
      `update app_releases
       set status = 'archived', updated_at = now()
       where platform = $1 and status = 'published'`,
      [current.platform],
    );
    const updated = await client.query(
      `update app_releases
       set status = 'published', published_at = now(), updated_at = now()
       where id = $1 and status = 'draft'`,
      [id],
    );
    if (!updated.rowCount) throw conflict('RELEASE_NOT_DRAFT', '这个版本已经不是待发布');
  });
  await writeAudit(context, admin, 'app_release.publish', id, `${current.platform} ${current.versionName}`);
  return requireRelease(context, id);
}

export function registerAppReleases(
  app: FastifyInstance,
  context: AppContext,
  adminAuth: { preHandler: (request: FastifyRequest, reply: FastifyReply) => Promise<void> },
) {
  app.get('/api/app-version', {
    config: { rateLimit: { max: 30, timeWindow: '1 minute' } },
  }, async (request) => {
    const query = checkQuery.parse(request.query);
    const empty = {
      update: false,
      force: false,
      versionName: '',
      versionCode: 0,
      notes: '',
      downloadUrl: '',
      fileSize: 0,
      sha256: '',
      storeUrl: '',
    };
    const row = await publishedRelease(context, query.platform);
    if (!row || row.versionCode <= query.versionCode) return empty;
    const downloadUrl = row.objectKey ? await signedDownload(context, row.objectKey) : '';
    return {
      update: true,
      force: row.force,
      versionName: row.versionName,
      versionCode: row.versionCode,
      notes: row.notes,
      downloadUrl,
      fileSize: Number(row.fileSize) || 0,
      sha256: row.sha256,
      storeUrl: row.storeUrl,
    };
  });

  app.post('/api/admin/app-releases/upload-grant', adminAuth, async (request) => {
    adminId(request);
    const input = grantSchema.parse(request.body);
    return packageGrant(context, releasePackageKey(input.platform));
  });

  app.get('/api/admin/app-releases', adminAuth, async (request) => {
    adminId(request);
    const platform = z.object({
      platform: z.enum(platforms).optional(),
    }).strict().parse(request.query).platform;
    const result = await context.db.query<ReleaseRow>(
      `select ${releaseSelect}
       from app_releases
       where ($1::text is null or platform = $1)
       order by created_at desc`,
      [platform ?? null],
    );
    return { items: await Promise.all(result.rows.map((row) => presentSaved(context, row))) };
  });

  app.post('/api/admin/app-releases', adminAuth, async (request, reply) => {
    const admin = adminId(request);
    const input = createSchema.parse(request.body);
    assertStoreUrl(input.platform, input.storeUrl);
    let fileSize = 0;
    let objectKey: string | null = null;
    let sha256 = '';
    let fileName = '';
    if (input.platform === 'ios') {
      if (input.objectKey) throw badRequest('PACKAGE_UNEXPECTED', 'iOS 不上传安装包，填写更新链接即可');
    } else {
      fileSize = await assertPackage(context, input.platform, input.objectKey, input.sha256);
      objectKey = input.objectKey;
      sha256 = input.sha256;
      fileName = input.fileName || input.objectKey.split('/').pop() || '';
    }
    let created;
    try {
      created = await context.db.query<{ id: string }>(
        `insert into app_releases(
           platform, version_name, version_code, notes, force_update, store_url,
           object_key, file_name, file_size, file_sha256
         ) values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
         returning id`,
        [
          input.platform, input.versionName, input.versionCode, input.notes, input.force,
          input.storeUrl, objectKey, fileName, fileSize, sha256,
        ],
      );
    } catch (error) {
      if ((error as { code?: string }).code === '23505') {
        throw conflict('VERSION_EXISTS', '这个平台已经有相同的版本号');
      }
      throw error;
    }
    const id = created.rows[0]!.id;
    await writeAudit(context, admin, 'app_release.create', id, `${input.platform} ${input.versionName}`);
    const row = input.publish ? await publishRelease(context, admin, id) : await requireRelease(context, id);
    return reply.code(201).send(await presentSaved(context, row));
  });

  app.post('/api/admin/app-releases/:id', adminAuth, async (request) => {
    const admin = adminId(request);
    const { id } = idParams.parse(request.params);
    const input = updateSchema.parse(request.body);
    const current = await requireRelease(context, id);
    if (current.status === 'archived') throw conflict('RELEASE_ARCHIVED', '已下线的版本不能再改');
    const storeUrl = input.storeUrl ?? current.storeUrl;
    assertStoreUrl(current.platform, storeUrl);
    await context.db.query(
      `update app_releases
       set notes = $2, force_update = $3, store_url = $4, updated_at = now()
       where id = $1`,
      [id, input.notes ?? current.notes, input.force ?? current.force, storeUrl],
    );
    await writeAudit(context, admin, 'app_release.update', id, `${current.platform} ${current.versionName}`);
    return presentSaved(context, await requireRelease(context, id));
  });

  app.post('/api/admin/app-releases/:id/publish', adminAuth, async (request) => {
    const { id } = idParams.parse(request.params);
    return presentSaved(context, await publishRelease(context, adminId(request), id));
  });

  app.post('/api/admin/app-releases/:id/archive', adminAuth, async (request) => {
    const admin = adminId(request);
    const { id } = idParams.parse(request.params);
    const current = await requireRelease(context, id);
    if (current.status !== 'published') throw conflict('RELEASE_NOT_PUBLISHED', '只有当前发布的版本可以下线');
    await context.db.query(
      `update app_releases set status = 'archived', updated_at = now() where id = $1`,
      [id],
    );
    await writeAudit(context, admin, 'app_release.archive', id, `${current.platform} ${current.versionName}`);
    return presentSaved(context, await requireRelease(context, id));
  });

  app.delete('/api/admin/app-releases/:id', adminAuth, async (request) => {
    const admin = adminId(request);
    const { id } = idParams.parse(request.params);
    const current = await requireRelease(context, id);
    if (current.status === 'published') throw conflict('RELEASE_PUBLISHED', '请先下线，再删除');
    if (current.objectKey) {
      await createStorageProvider(context.config).deleteObject(current.objectKey).catch(() => {});
    }
    await context.db.query(`delete from app_releases where id = $1`, [id]);
    await writeAudit(context, admin, 'app_release.delete', id, `${current.platform} ${current.versionName}`);
    return { ok: true };
  });
}
