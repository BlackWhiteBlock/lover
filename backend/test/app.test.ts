import assert from 'node:assert/strict';
import test from 'node:test';
import jwt from 'jsonwebtoken';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import type { Database } from '../src/db.js';
import { openApiDocument } from '../src/openapi.js';

function fakeDatabase(rows: unknown[] = []) {
  return {
    query: async () => ({ rows, rowCount: rows.length }),
  } as unknown as Database;
}

test('OpenAPI exposes only phone confirmation binding', () => {
  const paths = openApiDocument.paths as Record<string, unknown>;
  assert.ok(paths['/api/users/lookup']);
  assert.ok(paths['/api/couple-binds']);
  assert.ok(paths['/api/couple-binds/pending']);
  assert.ok(paths['/api/couple-binds/{id}/accept']);
  assert.equal(paths['/api/couple-invites'], undefined);
  assert.equal(paths['/api/couple-invites/accept'], undefined);
  assert.equal(paths['/invite/{code}'], undefined);
});

test('Fastify application boots and serves health', async () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    LOG_LEVEL: 'silent',
    STORAGE_DIR: './data/test-uploads',
  });
  const app = await buildApp(config, fakeDatabase([{ ok: 1 }]));
  try {
    const response = await app.inject({ method: 'GET', url: '/health' });
    assert.equal(response.statusCode, 200);
    assert.deepEqual(response.json(), {
      ok: true,
      service: 'lover-backend',
      checks: { database: 'up' },
    });
  } finally {
    await app.close();
  }
});

test('health and readiness fail when the database probe fails', async () => {
  const database = {
    query: async () => { throw new Error('database down'); },
  } as unknown as Database;
  const app = await buildApp(loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' }), database);
  try {
    for (const url of ['/health', '/ready']) {
      const response = await app.inject({ method: 'GET', url });
      assert.equal(response.statusCode, 503);
      assert.equal(response.json().checks.database, 'down');
    }
  } finally {
    await app.close();
  }
});

test('local signed media URL still requires current active membership', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const app = await buildApp(config, fakeDatabase([]));
  const assetId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const token = jwt.sign({
    type: 'download',
    assetId,
    objectKey: 'couples/space-a/2026-07/file.jpg',
    spaceId: 'space-a',
    sub: 'user-a',
  }, config.storage.signingSecret, { expiresIn: 60 });
  try {
    const response = await app.inject({
      method: 'GET',
      url: `/private-media/${assetId}?token=${encodeURIComponent(token)}`,
    });
    assert.equal(response.statusCode, 403);
    assert.equal(response.json().error.code, 'FORBIDDEN');
  } finally {
    await app.close();
  }
});

test('qiniu sign endpoint cannot sign an asset outside readable spaces', async () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    LOG_LEVEL: 'silent',
    STORAGE_PROVIDER: 'qiniu',
    QINIU_ACCESS_KEY: 'access',
    QINIU_SECRET_KEY: 'secret',
    QINIU_BUCKET: 'private',
    QINIU_DOWNLOAD_DOMAIN: 'private.example.com',
  });
  const database = {
    query: async (text: string) => {
      if (text.includes('from users u join auth_sessions')) {
        return {
          rowCount: 1,
          rows: [{
            id: 'user-a',
            phone: '13800138000',
            nickname: 'A',
            avatarUrl: null,
            gender: null,
            birthday: null,
            profileCompleted: true,
            personalSpaceId: 'space-a',
          }],
        };
      }
      // writeSpaceId / readableSpaceIds: unbound user → personal space only
      if (text.includes('from couple_links')) {
        return { rowCount: 0, rows: [] };
      }
      if (text.includes('personal_space_id from users')) {
        return { rowCount: 1, rows: [{ personal_space_id: 'space-a' }] };
      }
      return { rowCount: 0, rows: [] };
    },
  } as unknown as Database;
  const app = await buildApp(config, database);
  const accessToken = jwt.sign(
    { sub: 'user-a', sid: 'session-a', type: 'access' },
    config.jwt.accessSecret,
    { expiresIn: 60 },
  );
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/media-assets/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa/sign',
      headers: { authorization: `Bearer ${accessToken}` },
      payload: { variant: 'thumb' },
    });
    assert.equal(response.statusCode, 404);
    assert.equal(response.json().error.code, 'NOT_FOUND');
  } finally {
    await app.close();
  }
});

test('qiniu sign endpoint can sign personal-space assets after couple bind', async () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    LOG_LEVEL: 'silent',
    STORAGE_PROVIDER: 'qiniu',
    QINIU_ACCESS_KEY: 'access',
    QINIU_SECRET_KEY: 'secret',
    QINIU_BUCKET: 'private',
    QINIU_DOWNLOAD_DOMAIN: 'https://private.example.com',
  });
  const assetId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  const personalSpace = '11111111-1111-4111-8111-111111111111';
  const loverSpace = '22222222-2222-4222-8222-222222222222';
  const partnerSpace = '33333333-3333-4333-8333-333333333333';
  const objectKey = `couples/${personalSpace}/images/2026-07/abcd.jpg`;
  const database = {
    query: async (text: string, values?: unknown[]) => {
      if (text.includes('from users u join auth_sessions')) {
        return {
          rowCount: 1,
          rows: [{
            id: 'user-a',
            phone: '13800138000',
            nickname: 'A',
            avatarUrl: null,
            gender: null,
            birthday: null,
            profileCompleted: true,
            personalSpaceId: personalSpace,
          }],
        };
      }
      if (text.includes('from couple_links')) {
        return {
          rowCount: 1,
          rows: [{
            id: 'link-1',
            userAId: 'user-a',
            userBId: 'user-b',
            loverSpaceId: loverSpace,
            togetherDate: null,
            status: 'active',
          }],
        };
      }
      if (text.includes('personal_space_id from users')) {
        // readableSpaceIds: self then partner
        const userId = values?.[0];
        if (userId === 'user-a') return { rowCount: 1, rows: [{ personal_space_id: personalSpace }] };
        if (userId === 'user-b') return { rowCount: 1, rows: [{ personal_space_id: partnerSpace }] };
        return { rowCount: 0, rows: [] };
      }
      if (text.includes('from media_assets') && text.includes('any($2::uuid[])')) {
        assert.ok(Array.isArray(values?.[1]));
        assert.ok((values?.[1] as string[]).includes(personalSpace));
        return {
          rowCount: 1,
          rows: [{
            object_key: objectKey,
            mime_type: 'image/jpeg',
            provider: 'qiniu',
            bucket: 'private',
            space_id: personalSpace,
          }],
        };
      }
      throw new Error(`Unexpected database query: ${text}`);
    },
  } as unknown as Database;
  const app = await buildApp(config, database);
  const accessToken = jwt.sign(
    { sub: 'user-a', sid: 'session-a', type: 'access' },
    config.jwt.accessSecret,
    { expiresIn: 60 },
  );
  try {
    const response = await app.inject({
      method: 'POST',
      url: `/api/media-assets/${assetId}/sign`,
      headers: { authorization: `Bearer ${accessToken}` },
      payload: { variant: 'thumb' },
    });
    assert.equal(response.statusCode, 200);
    const body = response.json();
    assert.equal(body.provider, 'qiniu');
    assert.equal(body.variant, 'thumb');
    assert.match(body.url, /^https:\/\/private\.example\.com\//);
  } finally {
    await app.close();
  }
});

test('qiniu complete looks up the asset by owner before stat', async () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    LOG_LEVEL: 'silent',
    STORAGE_PROVIDER: 'qiniu',
    QINIU_ACCESS_KEY: 'access',
    QINIU_SECRET_KEY: 'secret',
    QINIU_BUCKET: 'private',
    QINIU_DOWNLOAD_DOMAIN: 'private.example.com',
  });
  const assetId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
  let checkedBoundary = false;
  const database = {
    query: async (text: string, values?: unknown[]) => {
      if (text.includes('from users u join auth_sessions')) {
        return {
          rowCount: 1,
          rows: [{
            id: 'user-a',
            phone: '13800138000',
            nickname: 'A',
            avatarUrl: null,
            gender: null,
            birthday: null,
            profileCompleted: true,
            personalSpaceId: 'space-a',
          }],
        };
      }
      if (text.includes('from media_assets') && text.includes('owner_id = $2')) {
        assert.deepEqual(values, [assetId, 'user-a']);
        checkedBoundary = true;
        return { rowCount: 0, rows: [] };
      }
      throw new Error('Unexpected database query');
    },
  } as unknown as Database;
  const app = await buildApp(config, database);
  const accessToken = jwt.sign(
    { sub: 'user-a', sid: 'session-a', type: 'access' },
    config.jwt.accessSecret,
    { expiresIn: 60 },
  );
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/media-assets/complete',
      headers: { authorization: `Bearer ${accessToken}` },
      payload: { assetId },
    });
    assert.equal(response.statusCode, 404);
    assert.equal(checkedBoundary, true);
  } finally {
    await app.close();
  }
});

test('login endpoint is API-rate-limited', async () => {
  const app = await buildApp(
    loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' }),
    fakeDatabase([]),
  );
  try {
    let response;
    for (let index = 0; index < 11; index += 1) {
      response = await app.inject({ method: 'POST', url: '/api/auth/sms/login', payload: {} });
    }
    assert.equal(response!.statusCode, 429);
    assert.equal(response!.json().error.code, 'RATE_LIMITED');
  } finally {
    await app.close();
  }
});

test('refresh endpoint is API-rate-limited', async () => {
  const app = await buildApp(
    loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' }),
    fakeDatabase([]),
  );
  try {
    let response;
    for (let index = 0; index < 31; index += 1) {
      response = await app.inject({
        method: 'POST',
        url: '/api/auth/refresh',
        payload: { refreshToken: 'invalid' },
      });
    }
    assert.equal(response!.statusCode, 429);
    assert.equal(response!.json().error.code, 'RATE_LIMITED');
  } finally {
    await app.close();
  }
});
