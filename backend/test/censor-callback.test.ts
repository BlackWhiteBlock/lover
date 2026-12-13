import assert from 'node:assert/strict';
import test from 'node:test';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import { parseCensorCallback } from '../src/modules/censor.js';
import type { Database } from '../src/db.js';

const sample = {
  id: 'z0.task',
  pipeline: '0.default',
  code: 0,
  desc: 'The fop was completed successfully',
  reqid: 'req',
  inputBucket: 'lover',
  inputKey: 'spaces/a/photo.jpg',
  items: [
    {
      code: 0,
      result: {
        disable: true,
        result: {
          suggestion: 'block',
          scenes: {
            pulp: { suggestion: 'block', result: { label: 'pulp', score: 0.98 } },
            terror: { suggestion: 'pass', result: { label: 'normal', score: 0.9 } },
          },
        },
      },
    },
  ],
};

test('censor callback keeps the file-level block suggestion', () => {
  const parsed = parseCensorCallback(sample);
  assert.ok(parsed);
  assert.equal(parsed.suggestion, 'block');
  assert.equal(parsed.disabledByQiniu, true);
  assert.equal(parsed.inputKey, 'spaces/a/photo.jpg');
  assert.equal(parsed.scenes.find((scene) => scene.scene === 'pulp')?.label, 'pulp');
});

test('censor callback ignores a body without a task id', () => {
  assert.equal(parseCensorCallback({ inputKey: 'a.jpg' }), null);
});

test('censor callback rejects a wrong token and stores a matching one', async () => {
  const config = loadConfig({
    NODE_ENV: 'test',
    LOG_LEVEL: 'silent',
    QINIU_CENSOR_CALLBACK_TOKEN: 'callback-secret',
  });
  const inserts: unknown[][] = [];
  const database = {
    query: async (sql: string, values?: unknown[]) => {
      if (sql.includes('from media_assets')) return { rowCount: 0, rows: [] };
      if (sql.includes('insert into qiniu_censor_records')) {
        inserts.push(values ?? []);
        return { rowCount: 1, rows: [] };
      }
      return { rowCount: 0, rows: [] };
    },
  } as unknown as Database;
  const app = await buildApp(config, database);
  try {
    const denied = await app.inject({
      method: 'POST',
      url: '/api/qiniu/censor/callback/wrong-secret',
      payload: sample,
    });
    assert.equal(denied.statusCode, 401);
    const accepted = await app.inject({
      method: 'POST',
      url: '/api/qiniu/censor/callback/callback-secret',
      payload: sample,
    });
    assert.equal(accepted.statusCode, 200);
    assert.equal(inserts.length, 1);
    assert.equal(inserts[0]?.[0], 'z0.task');
    assert.equal(inserts[0]?.[4], 'block');
  } finally {
    await app.close();
  }
});

test('censor callback stays closed until a token is configured', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const database = {
    query: async () => ({ rowCount: 0, rows: [] }),
  } as unknown as Database;
  const app = await buildApp(config, database);
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/qiniu/censor/callback/anything',
      payload: sample,
    });
    assert.equal(response.statusCode, 404);
  } finally {
    await app.close();
  }
});
