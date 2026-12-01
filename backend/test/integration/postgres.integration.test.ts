import assert from 'node:assert/strict';
import path from 'node:path';
import test from 'node:test';
import pg from 'pg';
import { applyMigrations } from '../../src/migrate-runner.js';

const databaseUrl = process.env.TEST_DATABASE_URL;

test('real PostgreSQL migrations and relationship constraints', {
  skip: databaseUrl ? false : 'TEST_DATABASE_URL is not configured',
}, async (t) => {
  const pool = new pg.Pool({ connectionString: databaseUrl });
  try {
    await pool.query('drop schema public cascade; create schema public');
    const migrationsDir = path.resolve(import.meta.dirname, '../../db/migrations');
    const first = await applyMigrations(pool, migrationsDir);
    assert.ok(first.length >= 23);
    assert.deepEqual(await applyMigrations(pool, migrationsDir), []);
    const recorded = await pool.query<{ count: number }>('select count(*)::int as count from schema_migrations');
    assert.equal(recorded.rows[0]!.count, first.length);

    const users = await pool.query<{ id: string }>(`
      insert into users(phone, nickname)
      values ('13800000001', 'A'), ('13800000002', 'B'), ('13800000003', 'C'), ('13800000004', 'D')
      returning id
    `);
    const [a, b, c, d] = users.rows.map((row) => row.id) as [string, string, string, string];

    await t.test('space capacity remains correct under concurrent inserts', async () => {
      const space = await pool.query<{ id: string }>(
        `insert into couple_spaces(name, kind) values ('并发空间', 'lover') returning id`,
      );
      const spaceId = space.rows[0]!.id;
      await pool.query(`insert into couple_members(space_id, user_id) values ($1, $2)`, [spaceId, a]);
      const results = await Promise.allSettled([
        pool.query(`insert into couple_members(space_id, user_id) values ($1, $2)`, [spaceId, b]),
        pool.query(`insert into couple_members(space_id, user_id) values ($1, $2)`, [spaceId, c]),
      ]);
      assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
      const count = await pool.query<{ count: number }>(
        `select count(*)::int as count from couple_members where space_id = $1 and status = 'active'`,
        [spaceId],
      );
      assert.equal(count.rows[0]!.count, 2);
    });

    await t.test('pending bind uniqueness expires stale rows and serializes contenders', async () => {
      await pool.query(
        `insert into couple_bind_requests(requester_id, target_user_id, expires_at)
         values ($1, $2, now() - interval '1 minute')`,
        [a, d],
      );
      await pool.query(
        `insert into couple_bind_requests(requester_id, target_user_id, expires_at)
         values ($1, $2, now() + interval '1 hour')`,
        [b, d],
      );
      const expired = await pool.query<{ status: string }>(
        `select status from couple_bind_requests where requester_id = $1 and target_user_id = $2`,
        [a, d],
      );
      assert.equal(expired.rows[0]!.status, 'expired');

      await pool.query(`update couple_bind_requests set status = 'cancelled' where status = 'pending'`);
      const results = await Promise.allSettled([
        pool.query(
          `insert into couple_bind_requests(requester_id, target_user_id) values ($1, $2)`,
          [a, d],
        ),
        pool.query(
          `insert into couple_bind_requests(requester_id, target_user_id) values ($1, $2)`,
          [c, d],
        ),
      ]);
      assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
      const rejected = results.find((result) => result.status === 'rejected');
      assert.equal((rejected as PromiseRejectedResult).reason.code, '23505');
    });

    await t.test('a user cannot gain two active links in opposite columns', async () => {
      const spaces = await pool.query<{ id: string }>(`
        insert into couple_spaces(name, kind)
        values ('关系一', 'lover'), ('关系二', 'lover')
        returning id
      `);
      const results = await Promise.allSettled([
        pool.query(
          `insert into couple_links(user_a_id, user_b_id, lover_space_id) values ($1, $2, $3)`,
          [a, b, spaces.rows[0]!.id],
        ),
        pool.query(
          `insert into couple_links(user_a_id, user_b_id, lover_space_id) values ($1, $2, $3)`,
          [c, a, spaces.rows[1]!.id],
        ),
      ]);
      assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
      const rejected = results.find((result) => result.status === 'rejected');
      assert.equal((rejected as PromiseRejectedResult).reason.code, '23505');
    });
  } finally {
    await pool.end();
  }
});
