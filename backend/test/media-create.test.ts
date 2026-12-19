import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import test, { type TestContext } from 'node:test';
import { setImmediate } from 'node:timers/promises';
import Fastify from 'fastify';
import { loadConfig } from '../src/config.js';
import type { Database } from '../src/db.js';
import { errorHandler } from '../src/errors.js';
import { registerMedia } from '../src/modules/media.js';

const unavailable = randomUUID();

function setup(t: TestContext) {
  const state = { bound: true, activities: 0, pushes: 0, contenders: 0 };
  const keys = new Map<string, string | null>();
  const pending = new Map<string, Promise<void>>();
  const items = new Map<string, { id: string; spaceId: string }>();
  const parts: Array<{ mediaItemId: string; assetId: string }> = [];
  const rows = (...values: unknown[]) => ({ rows: values, rowCount: values.length });

  async function query(sql: string, args: unknown[] = []) {
    if (sql.includes('from couple_links')) {
      return state.bound ? rows({ id: 'link', userAId: 'a', userBId: 'b', loverSpaceId: 'shared' }) : rows();
    }
    if (sql.includes('from users')) return rows({ personal_space_id: `personal-${args[0]}` });
    if (sql.includes('from media_assets')) {
      const ids = args[1] as string[];
      return rows(...ids.filter((id) => id !== unavailable).map((id) => ({ id })));
    }
    if (sql.startsWith('insert into media_items(')) {
      const [spaceId, uploaderId, caption, mediaDate] = args as [string, string, string, string];
      const item = { id: randomUUID(), spaceId, uploaderId, caption, mediaDate, createdAt: new Date() };
      items.set(item.id, item);
      return rows(item);
    }
    if (sql.startsWith('insert into media_item_assets')) {
      const [mediaItemId, sortOrder, type, assetId, thumbnailAssetId] = args as [string, number, string, string, string | null];
      const part = { id: randomUUID(), mediaItemId, sortOrder, type, assetId, thumbnailAssetId };
      parts.push(part);
      return rows(part);
    }
    if (sql.includes('from media_create_keys')) return rows({ media_item_id: keys.get(`${args[0]}:${args[1]}`) });
    if (sql.includes('from media_items where id')) {
      assert.match(sql, /space_id = any\(\$2::uuid\[\]\)/);
      const [id, spaces] = args as [string, string[]];
      const item = items.get(id);
      return item && spaces.includes(item.spaceId) ? rows(item) : rows();
    }
    if (sql.includes('from media_item_assets mia')) {
      const ids = args[0] as string[];
      return rows(...parts.filter((p) => ids.includes(p.mediaItemId)));
    }
    if (sql.includes('left join outing_invites')) return rows();
    if (sql.includes('insert into partner_activity_events')) {
      state.activities++;
      return rows();
    }
    if (sql.includes('from push_devices')) {
      state.pushes++;
      return rows();
    }
    throw new Error(`Unexpected SQL: ${sql}`);
  }

  // 模拟 PostgreSQL 唯一键等待：提交才公布关联，回滚释放任务键。
  async function transaction(work: (client: { query: typeof query }) => Promise<unknown>) {
    let claim: string | undefined;
    let mediaId: string | undefined;
    let release: () => void;
    try {
      const result = await work({
        async query(sql, args = []) {
          const key = `${args[0]}:${args[1]}`;
          if (sql.startsWith('insert into media_create_keys')) {
            assert.match(sql, /on conflict \(uploader_id, idempotency_key\) do nothing/);
            while (pending.has(key)) {
              state.contenders++;
              await pending.get(key);
            }
            if (keys.has(key)) return rows();
            claim = key;
            pending.set(key, new Promise<void>((resolve) => { release = resolve; }));
            await setImmediate();
            return { rows: [], rowCount: 1 };
          }
          if (sql.startsWith('update media_create_keys')) {
            assert.equal(key, claim);
            assert.equal(typeof args[2], 'string');
            mediaId = args[2] as string;
            return { rows: [], rowCount: 1 };
          }
          return query(sql, args);
        },
      });
      if (claim) {
        assert.ok(mediaId);
        keys.set(claim, mediaId);
      }
      return result;
    } finally {
      if (claim) {
        pending.delete(claim);
        release!();
      }
    }
  }

  const app = Fastify();
  t.after(() => app.close());
  app.setErrorHandler(errorHandler);
  const db = { transaction, query } as unknown as Database;
  registerMedia(app, { db, config: loadConfig({ NODE_ENV: 'test' }) }, async (request) => {
    const id = String(request.headers['x-test-user']);
    request.user = { id, nickname: id, phone: '', avatarUrl: null };
  });
  const post = (key?: string, assetId = randomUUID(), user = 'a') => app.inject({
    method: 'POST',
    url: '/api/media',
    headers: { 'x-test-user': user, ...(key === undefined ? {} : { 'Idempotency-Key': key }) },
    payload: { mediaDate: '2026-12-19', assets: [{ type: 'image', assetId }] },
  });
  return { post, state, keys, items, parts };
}

test('concurrent and serial retries with new asset IDs return the original item and notify once', async (t) => {
  const { post, state, items, parts } = setup(t);
  const key = 'Job_9-'.padEnd(80, 'a');
  const responses = await Promise.all(Array.from({ length: 6 }, () => post(key)));
  responses.push(await post(key, unavailable));
  assert.ok(state.contenders > 0);
  assert.equal(items.size, 1);
  assert.equal(parts.length, 1);
  for (const response of responses) {
    assert.equal(response.statusCode, 201, response.body);
    assert.deepEqual(response.json(), responses[0]!.json());
    assert.equal(response.json().assets[0].assetId, parts[0]!.assetId);
  }
  assert.equal(state.activities, 1);
  assert.equal(state.pushes, 1);
});

test('legacy requests, different keys and different uploaders create independent media', async (t) => {
  const { post, keys, state } = setup(t);
  const responses = [await post(), await post(), await post('a'), await post('A'), await post('a', undefined, 'b')];
  assert.ok(responses.every((r) => r.statusCode === 201));
  assert.equal(new Set(responses.map((r) => r.json().id)).size, 5);
  assert.equal(keys.size, 3);
  assert.equal(state.pushes, 5);
});

test('invalid headers are rejected and an asset validation failure does not consume the key', async (t) => {
  const { post, keys, items } = setup(t);
  for (const key of ['', 'bad key', 'bad.key', 'x'.repeat(81)]) {
    assert.equal((await post(key)).statusCode, 400);
  }
  const failed = await post('retry', unavailable);
  assert.equal(failed.statusCode, 400);
  assert.equal(failed.json().error.code, 'ASSET_NOT_READY');
  assert.equal(keys.size, 0);
  assert.equal(items.size, 0);
  assert.equal((await post('retry')).statusCode, 201);
});

test('a replay cannot reveal an inaccessible item or recreate a deleted one', async (t) => {
  const { post, keys, state, items } = setup(t);
  assert.equal((await post('job')).statusCode, 201);
  state.bound = false;
  assert.equal((await post('job')).statusCode, 404);
  assert.equal(items.size, 1);
  state.bound = true;
  items.clear();
  keys.set('a:job', null);
  assert.equal((await post('job')).statusCode, 404);
  assert.equal(items.size, 0);
  assert.equal(state.activities, 1);
  assert.equal(state.pushes, 1);
});
