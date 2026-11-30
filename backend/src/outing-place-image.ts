import { randomBytes } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import jwt from 'jsonwebtoken';
import qiniu from 'qiniu';
import type { FastifyReply, FastifyRequest } from 'fastify';
import type { Config } from './config.js';
import type { AppContext } from './types.js';
import { badRequest } from './errors.js';
import { assertSafeObjectKey } from './storage/object-key.js';
import { resolveLocalObjectPath } from './storage/local.js';
import { createStorageProvider } from './storage/provider.js';

const MAX_BYTES = 5 * 1024 * 1024;
const ALLOWED = new Set(['image/jpeg', 'image/png', 'image/webp']);

export type PlaceImageFields = {
  id: string;
  imageKey: string | null;
  imageMime: string | null;
};

function extensionFor(mime: string) {
  if (mime === 'image/png') return 'png';
  if (mime === 'image/webp') return 'webp';
  return 'jpg';
}

function normalizeMime(value: string) {
  const mime = value.toLowerCase().split(';')[0]?.trim() ?? '';
  return mime === 'image/jpg' ? 'image/jpeg' : mime;
}

export async function putStoredObject(config: Config, objectKey: string, body: Buffer, mime: string) {
  const provider = createStorageProvider(config);
  if (provider.name === 'local') {
    const target = resolveLocalObjectPath(config.storage.dir, objectKey);
    await fs.mkdir(path.dirname(target), { recursive: true });
    await fs.writeFile(target, body);
    return;
  }
  const mac = new qiniu.auth.digest.Mac(
    config.storage.qiniu.accessKey,
    config.storage.qiniu.secretKey,
  );
  const policy = new qiniu.rs.PutPolicy({
    scope: `${config.storage.qiniu.bucket}:${objectKey}`,
    expires: 600,
    insertOnly: 1,
  });
  const extra = new qiniu.form_up.PutExtra();
  extra.mimeType = mime;
  const uploader = new qiniu.form_up.FormUploader(new qiniu.conf.Config());
  const result = await uploader.put(policy.uploadToken(mac), objectKey, body, extra);
  if (!result.ok()) {
    const detail = result.data as { error?: string } | undefined;
    throw new Error(detail?.error || '背景图上传失败');
  }
}

export async function signOutingPlaceImage(context: AppContext, place: PlaceImageFields) {
  if (!place.imageKey || !place.imageMime) return null;
  try {
    assertSafeObjectKey(place.imageKey);
  } catch {
    return null;
  }
  const provider = createStorageProvider(context.config);
  if (provider.name === 'qiniu') {
    const signed = await provider.signDownload(place.imageKey, place.imageMime, 'original');
    return signed.url;
  }
  const token = jwt.sign(
    { type: 'outing-place-image', placeId: place.id, objectKey: place.imageKey },
    context.config.storage.signingSecret,
    { expiresIn: context.config.storage.tokenTtlSeconds },
  );
  return `${context.config.publicBaseUrl}/api/outing-place-images/${place.id}?token=${encodeURIComponent(token)}`;
}

export async function readOutingPlaceImage(
  context: AppContext,
  request: FastifyRequest,
  reply: FastifyReply,
) {
  const placeId = (request.params as { id?: string }).id ?? '';
  const token = typeof (request.query as { token?: string }).token === 'string'
    ? (request.query as { token: string }).token
    : '';
  type ImageToken = { type?: string; placeId?: string; objectKey?: string };
  let claims: ImageToken;
  try {
    claims = jwt.verify(token, context.config.storage.signingSecret) as ImageToken;
  } catch {
    return reply.code(401).send({ error: { code: 'UNAUTHORIZED', message: '图片链接已失效' } });
  }
  if (claims.type !== 'outing-place-image' || claims.placeId !== placeId || !claims.objectKey) {
    return reply.code(401).send({ error: { code: 'UNAUTHORIZED', message: '图片链接已失效' } });
  }
  const found = await context.db.query<{ imageKey: string | null; imageMime: string | null }>(
    `select image_key as "imageKey", image_mime as "imageMime" from outing_places where id = $1`,
    [placeId],
  );
  const row = found.rows[0];
  if (!row?.imageKey || row.imageKey !== claims.objectKey) {
    return reply.code(404).send({ error: { code: 'NOT_FOUND', message: '背景图不存在' } });
  }
  const provider = createStorageProvider(context.config);
  if (provider.name !== 'local') {
    return reply.code(404).send({ error: { code: 'NOT_FOUND', message: '背景图不存在' } });
  }
  const filePath = resolveLocalObjectPath(context.config.storage.dir, row.imageKey);
  const body = await fs.readFile(filePath);
  return reply.type(row.imageMime || 'image/jpeg').send(body);
}

export async function saveOutingPlaceImage(context: AppContext, placeId: string, request: FastifyRequest) {
  const current = await context.db.query<PlaceImageFields>(
    `select id, image_key as "imageKey", image_mime as "imageMime"
     from outing_places where id = $1`,
    [placeId],
  );
  const place = current.rows[0];
  if (!place) return null;
  const part = await request.file({ limits: { fileSize: MAX_BYTES } });
  if (!part) throw badRequest('FILE_REQUIRED', '请选择背景图');
  const mime = normalizeMime(part.mimetype);
  if (!ALLOWED.has(mime)) throw badRequest('IMAGE_TYPE', '请上传 JPG、PNG 或 WebP');
  const body = await part.toBuffer();
  if (part.file.truncated || body.length > MAX_BYTES) {
    throw badRequest('IMAGE_TOO_LARGE', '背景图不能超过 5MB');
  }
  const objectKey = assertSafeObjectKey(
    `outing-places/${placeId}/${randomBytes(12).toString('hex')}.${extensionFor(mime)}`,
  );
  await putStoredObject(context.config, objectKey, body, mime);
  await context.db.query(
    `update outing_places set image_key = $2, image_mime = $3 where id = $1`,
    [placeId, objectKey, mime],
  );
  if (place.imageKey && place.imageKey !== objectKey) {
    await createStorageProvider(context.config).deleteObject(place.imageKey).catch(() => {});
  }
  return signOutingPlaceImage(context, { id: placeId, imageKey: objectKey, imageMime: mime });
}
