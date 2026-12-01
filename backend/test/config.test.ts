import assert from 'node:assert/strict';
import test from 'node:test';
import { loadConfig } from '../src/config.js';

const productionBase: NodeJS.ProcessEnv = {
  NODE_ENV: 'production',
  JWT_ACCESS_SECRET: 'production-access-secret',
  JWT_REFRESH_SECRET: 'production-refresh-secret',
  SMS_PROVIDER: 'aliyun',
  ALIYUN_SMS_ACCESS_KEY_ID: 'sms-access',
  ALIYUN_SMS_ACCESS_KEY_SECRET: 'sms-secret',
  ALIYUN_SMS_SIGN_NAME: 'Lover',
  ALIYUN_SMS_TEMPLATE_CODE: 'SMS_123',
  STORAGE_SIGNING_SECRET: 'production-storage-signing-secret',
};

test('production fails fast when storage is local', () => {
  assert.throws(
    () => loadConfig({ ...productionBase, STORAGE_PROVIDER: 'local' }),
    /STORAGE_PROVIDER must be qiniu/,
  );
});

test('production fails fast with the default storage signing secret', () => {
  assert.throws(
    () => loadConfig({
      ...productionBase,
      STORAGE_SIGNING_SECRET: 'dev-storage-secret-change-me',
      STORAGE_PROVIDER: 'qiniu',
      QINIU_ACCESS_KEY: 'qiniu-access',
      QINIU_SECRET_KEY: 'qiniu-secret',
      QINIU_BUCKET: 'lover-private',
      QINIU_DOWNLOAD_DOMAIN: 'https://private.example.com',
    }),
    /STORAGE_SIGNING_SECRET/,
  );
});

test('qiniu selection fails fast when any required setting is missing', () => {
  assert.throws(
    () => loadConfig({ NODE_ENV: 'test', STORAGE_PROVIDER: 'qiniu', QINIU_ACCESS_KEY: 'access' }),
    /QINIU_SECRET_KEY.*QINIU_BUCKET.*QINIU_DOWNLOAD_DOMAIN/,
  );
});

test('complete production qiniu configuration is accepted and normalized', () => {
  const config = loadConfig({
    ...productionBase,
    STORAGE_PROVIDER: 'qiniu',
    QINIU_ACCESS_KEY: 'qiniu-access',
    QINIU_SECRET_KEY: 'qiniu-secret',
    QINIU_BUCKET: 'lover-private',
    QINIU_UPLOAD_URL: 'https://upload.qiniup.com/',
    QINIU_DOWNLOAD_DOMAIN: 'private.example.com/',
  });
  assert.equal(config.storage.provider, 'qiniu');
  assert.equal(config.storage.qiniu.uploadUrl, 'https://upload.qiniup.com');
  assert.equal(config.storage.qiniu.downloadDomain, 'https://private.example.com');
});

test('STORAGE_DRIVER is accepted as alias when STORAGE_PROVIDER is unset', () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    STORAGE_DRIVER: 'qiniu',
    QINIU_ACCESS_KEY: 'qiniu-access',
    QINIU_SECRET_KEY: 'qiniu-secret',
    QINIU_BUCKET: 'lover-private',
    QINIU_DOWNLOAD_DOMAIN: 'https://private.example.com',
  });
  assert.equal(config.storage.provider, 'qiniu');
});

test('PUBLIC_BASE_URL ignores a trailing comment and surrounding quotes', () => {
  const commented = loadConfig({
    NODE_ENV: 'development',
    PUBLIC_BASE_URL: 'https://api.loverlyy.space # 对外地址',
  });
  const quoted = loadConfig({
    NODE_ENV: 'development',
    PUBLIC_BASE_URL: '"https://api.loverlyy.space"',
  });
  assert.equal(commented.publicBaseUrl, 'https://api.loverlyy.space');
  assert.equal(quoted.publicBaseUrl, 'https://api.loverlyy.space');
});

test('PUBLIC_BASE_URL rejects a value that is still not a URL', () => {
  assert.throws(
    () => loadConfig({ NODE_ENV: 'development', PUBLIC_BASE_URL: 'https://api.loverlyy.space extra' }),
    /PUBLIC_BASE_URL 不是合法网址/,
  );
});

test('STORAGE_PROVIDER wins over STORAGE_DRIVER when both are set', () => {
  const config = loadConfig({
    NODE_ENV: 'development',
    STORAGE_PROVIDER: 'local',
    STORAGE_DRIVER: 'qiniu',
  });
  assert.equal(config.storage.provider, 'local');
});
