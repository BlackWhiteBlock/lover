import assert from 'node:assert/strict';
import test from 'node:test';
import jwt from 'jsonwebtoken';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import type { Database } from '../src/db.js';
import {
  canCompleteOuting,
  isPublishedMedia,
  outingRole,
  pickNextPlace,
} from '../src/outing-rules.js';

test('outing role distinguishes initiator and recipient', () => {
  assert.equal(outingRole('a', 'b', 'a'), 'initiator');
  assert.equal(outingRole('a', 'b', 'b'), 'recipient');
  assert.equal(outingRole('a', 'b', 'c'), null);
});

test('unpublished outing media stays out of the gallery', () => {
  assert.equal(isPublishedMedia('upload', null), true);
  assert.equal(isPublishedMedia('outing', null), false);
  assert.equal(isPublishedMedia('outing', '2026-11-29T00:00:00.000Z'), true);
});

test('completing an outing requires at least one photo or video', () => {
  assert.equal(canCompleteOuting(0), false);
  assert.equal(canCompleteOuting(1), true);
});

test('redraw avoids the place just shown when another exists', () => {
  const places = [{ id: '1' }, { id: '2' }];
  for (let i = 0; i < 20; i += 1) {
    assert.equal(pickNextPlace(places, '1')?.id, '2');
  }
  assert.equal(pickNextPlace([{ id: '1' }], '1')?.id, '1');
  assert.equal(pickNextPlace([], null), null);
});

test('unlinked users cannot create an outing', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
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
      if (text.includes('from couple_links')) return { rowCount: 0, rows: [] };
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
      url: '/api/outings',
      headers: { authorization: `Bearer ${accessToken}` },
      payload: { placeId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' },
    });
    assert.equal(response.statusCode, 403);
    assert.match(response.json().error.message, /绑定/);
  } finally {
    await app.close();
  }
});
