import fs from 'node:fs/promises';
import qiniu from 'qiniu';
import type { Config } from '../config.js';
import { assertSafeObjectKey } from './object-key.js';
import { resolveLocalObjectPath } from './local.js';

export type StorageProviderName = 'local' | 'qiniu';
export type DownloadVariant = 'original' | 'thumb';

export interface UploadGrantInput {
  assetId: string;
  objectKey: string;
  mimeType: string;
  sizeBytes: number;
  localUploadToken?: string;
}

export interface UploadGrant {
  provider: StorageProviderName;
  uploadToken: string;
  uploadUrl: string;
  objectKey: string;
  expiresIn: number;
  uploadFields?: Record<string, string>;
}

export interface StoredObjectInfo {
  sizeBytes: number;
  mimeType?: string;
  hash?: string;
}

export interface StorageProvider {
  readonly name: StorageProviderName;
  readonly bucket: string | null;
  createUploadGrant(input: UploadGrantInput): Promise<UploadGrant>;
  statObject(objectKey: string): Promise<StoredObjectInfo>;
  signDownload(objectKey: string, mimeType: string, variant: DownloadVariant): Promise<{ url: string; expiresIn: number }>;
  deleteObject(objectKey: string): Promise<void>;
}

export interface QiniuManager {
  stat(bucket: string, key: string): ReturnType<qiniu.rs.BucketManager['stat']>;
  delete(bucket: string, key: string, callback: (err: any, resp: any) => void): void;
  privateDownloadUrl(domain: string, key: string, deadline: number): string;
}

export class LocalStorageProvider implements StorageProvider {
  readonly name = 'local' as const;
  readonly bucket = null;

  constructor(private readonly config: Config) {}

  async createUploadGrant(input: UploadGrantInput): Promise<UploadGrant> {
    if (!input.localUploadToken) throw new Error('Local upload token is required');
    return {
      provider: this.name,
      uploadToken: input.localUploadToken,
      uploadUrl: `${this.config.publicBaseUrl}/api/media-assets/local-upload`,
      objectKey: input.objectKey,
      expiresIn: this.config.storage.tokenTtlSeconds,
    };
  }

  async statObject(objectKey: string): Promise<StoredObjectInfo> {
    const stat = await fs.stat(resolveLocalObjectPath(this.config.storage.dir, objectKey));
    if (!stat.isFile()) throw new Error('Stored object is not a file');
    return { sizeBytes: stat.size };
  }

  async signDownload(): Promise<{ url: string; expiresIn: number }> {
    throw new Error('Local downloads are signed by the application route');
  }

  async deleteObject(objectKey: string): Promise<void> {
    const filePath = resolveLocalObjectPath(this.config.storage.dir, objectKey);
    await fs.unlink(filePath).catch(() => {});
  }
}

export class QiniuStorageProvider implements StorageProvider {
  readonly name = 'qiniu' as const;
  readonly bucket: string;

  constructor(
    private readonly config: Config,
    private readonly managerFactory?: () => QiniuManager,
  ) {
    this.bucket = config.storage.qiniu.bucket;
  }

  private mac() {
    return new qiniu.auth.digest.Mac(
      this.config.storage.qiniu.accessKey,
      this.config.storage.qiniu.secretKey,
    );
  }

  private manager() {
    return this.managerFactory?.() ?? new qiniu.rs.BucketManager(this.mac(), new qiniu.conf.Config());
  }

  async createUploadGrant(input: UploadGrantInput): Promise<UploadGrant> {
    assertSafeObjectKey(input.objectKey);
    // MediaStore / 部分机型申报的 size、MIME 可能与实际上传略有偏差。
    // 视频若申报过小，精确 fsizeLimit 会让七牛直接 413，故视频放宽到业务上限。
    const isVideo = input.mimeType.startsWith('video/');
    const slack = Math.max(256 * 1024, Math.ceil(input.sizeBytes * 0.02));
    // 图片同样按白名单放宽：部分机型申报 MIME 与实际字节不一致（如相册把 HEIC 转码成 JPEG），
    // 精确 mimeLimit + detectMime 会直接拒绝纯图片上传。
    const mimeLimit = isVideo
      ? 'video/mp4;video/quicktime;video/3gpp;video/3gpp2;video/webm;video/x-matroska'
      : 'image/jpeg;image/png;image/webp;image/heic;image/heif';
    const policy = new qiniu.rs.PutPolicy({
      scope: `${this.bucket}:${input.objectKey}`,
      expires: this.config.storage.tokenTtlSeconds,
      insertOnly: 1,
      forceSaveKey: true,
      saveKey: input.objectKey,
      fsizeMin: isVideo ? 1 : Math.max(1, input.sizeBytes - slack),
      fsizeLimit: isVideo ? 300 * 1024 * 1024 : input.sizeBytes + slack,
      mimeLimit,
      detectMime: 1,
      returnBody: JSON.stringify({
        key: '$(key)',
        hash: '$(etag)',
        size: '$(fsize)',
        mimeType: '$(mimeType)',
      }),
    });
    return {
      provider: this.name,
      uploadToken: policy.uploadToken(this.mac()),
      uploadUrl: this.config.storage.qiniu.uploadUrl,
      objectKey: input.objectKey,
      expiresIn: this.config.storage.tokenTtlSeconds,
      uploadFields: { key: input.objectKey },
    };
  }

  async statObject(objectKey: string): Promise<StoredObjectInfo> {
    assertSafeObjectKey(objectKey);
    const response = await this.manager().stat(this.bucket, objectKey);
    if (!response.ok()) throw new Error(`Qiniu stat failed: ${response.data.error ?? 'unknown error'}`);
    const data = response.data;
    if (typeof data.fsize !== 'number' || !data.mimeType) throw new Error('Qiniu stat returned incomplete metadata');
    return {
      sizeBytes: data.fsize,
      mimeType: data.mimeType,
      hash: data.hash,
    };
  }

  async signDownload(objectKey: string, mimeType: string, variant: DownloadVariant) {
    assertSafeObjectKey(objectKey);
    // HEIC 等格式走 imageMogr2 时常失败；缩略图对其直接签原图。
    const canProcess = mimeType.startsWith('image/') && !mimeType.includes('heic') && !mimeType.includes('heif');
    // blur/Nx0 在七牛侧经常直接 4xx；自动剥掉，避免列表签名成功但图片加载失败。
    const processQuery = variant === 'thumb' && canProcess
      ? sanitizeImageThumbFop(this.config.storage.qiniu.imageThumbFop)
      : '';
    const key = processQuery ? `${objectKey}?${processQuery}` : objectKey;
    const expiresIn = this.config.storage.qiniu.downloadExpiresSeconds;
    const deadline = Math.floor(Date.now() / 1000) + expiresIn;
    return {
      url: this.manager().privateDownloadUrl(this.config.storage.qiniu.downloadDomain, key, deadline),
      expiresIn,
    };
  }

  async deleteObject(objectKey: string): Promise<void> {
    await new Promise<void>((resolve, reject) => {
      this.manager().delete(this.bucket, objectKey, (err) => {
        if (err && (err as any).code !== 612) reject(err); // 612 = not found, ignore
        else resolve();
      });
    });
  }
}

function sanitizeImageThumbFop(fop: string): string {
  return fop
    .replace(/\/?blur\/\d+x0(?=\/|$)/g, '')
    .replace(/\/{2,}/g, '/')
    .replace(/\/$/, '');
}

export function createStorageProvider(config: Config): StorageProvider {
  return config.storage.provider === 'qiniu'
    ? new QiniuStorageProvider(config)
    : new LocalStorageProvider(config);
}
