import assert from 'node:assert/strict';
import test from 'node:test';
import { buildApp } from '../src/app.js';
import { loadConfig } from '../src/config.js';
import type { Database } from '../src/db.js';

const userId = 'bfcd54ae-6b39-4186-a244-d9941929cf37';

test('user detail stays available when the account has no couple space', async () => {
  const config = loadConfig({ NODE_ENV: 'test', LOG_LEVEL: 'silent' });
  const sql: string[] = [];
  const database = {
    query: async (text: string) => {
      sql.push(text);
      if (text.includes('count(*)::text as count from admin_users')) {
        return { rowCount: 1, rows: [{ count: '1' }] };
      }
      if (text.includes('from admin_sessions')) {
        return {
          rowCount: 1,
          rows: [{ id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa', username: 'ops', displayName: '运营' }],
        };
      }
      if (text.includes('from users where id = $1') && text.includes('hasAvatar')) {
        return {
          rowCount: 1,
          rows: [{
            id: userId,
            phone: '13800000000',
            nickname: '小满',
            gender: null,
            birthday: null,
            profileCompleted: true,
            hasAvatar: false,
            hasCoupleCover: false,
            createdAt: new Date('2026-01-01T00:00:00Z'),
            updatedAt: new Date('2026-01-02T00:00:00Z'),
            disabledAt: null,
          }],
        };
      }
      if (text.includes('from couple_links l')) return { rowCount: 0, rows: [] };
      if (text.includes('from users u') && text.includes('as media')) {
        return {
          rowCount: 1,
          rows: [{ media: 0, outingMedia: 0, letters: 0, capsules: 0, anniversaries: 0 }],
        };
      }
      if (text.includes('from outing_invites') && text.includes('as pending')) {
        return { rowCount: 1, rows: [{ pending: 0, accepted: 0, declined: 0, cancelled: 0 }] };
      }
      if (text.includes('from auth_sessions')) {
        return { rowCount: 1, rows: [{ total: 0, active: 0, lastSeenAt: null }] };
      }
      return { rowCount: 0, rows: [] };
    },
  } as unknown as Database;
  const app = await buildApp(config, database);
  try {
    const response = await app.inject({
      method: 'GET',
      url: `/api/admin/users/${userId}`,
      headers: { authorization: 'Bearer admin-session-token' },
    });
    assert.equal(response.statusCode, 200);
    const body = response.json();
    assert.equal(body.user.phone, '13800000000');
    assert.equal(body.couple, null);
    assert.equal(body.content.media, 0);
    assert.equal(sql.some((query) => query.includes('letters.content') || query.includes('caption')), false);
  } finally {
    await app.close();
  }
});
