import assert from 'node:assert/strict';
import test from 'node:test';
import jwt from 'jsonwebtoken';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import type { Database } from '../src/db.js';

test('app access tokens cannot call admin routes', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const database = {
    query: async () => ({ rowCount: 0, rows: [] }),
  } as unknown as Database;
  const app = await buildApp(config, database);
  const accessToken = jwt.sign(
    { sub: 'user-a', sid: 'session-a', type: 'access' },
    config.jwt.accessSecret,
    { expiresIn: 60 },
  );
  try {
    const response = await app.inject({
      method: 'GET',
      url: '/api/admin/me',
      headers: { authorization: `Bearer ${accessToken}` },
    });
    assert.equal(response.statusCode, 401);
  } finally {
    await app.close();
  }
});

test('admin login ignores the demo fields sent by the login page', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const database = {
    query: async () => ({ rowCount: 0, rows: [] }),
  } as unknown as Database;
  const app = await buildApp(config, database);
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/admin/auth/login',
      payload: {
        selectAccount: 'vben',
        username: 'admin',
        password: '123456',
        captcha: true,
      },
    });
    assert.equal(response.statusCode, 401);
    assert.equal(response.json().error.message, '用户名或密码错误');
  } finally {
    await app.close();
  }
});

test('admin login rejects an empty body', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const database = {
    query: async () => ({ rowCount: 0, rows: [] }),
  } as unknown as Database;
  const app = await buildApp(config, database);
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/admin/auth/login',
      payload: {},
    });
    assert.equal(response.statusCode, 400);
  } finally {
    await app.close();
  }
});
