import fs from 'node:fs/promises';
import path from 'node:path';
import type { Pool } from 'pg';
import { orderedMigrationNames } from './migrations.js';

export async function applyMigrations(pool: Pool, migrationsDir: string): Promise<string[]> {
  await pool.query(`
    create table if not exists schema_migrations (
      name text primary key,
      applied_at timestamptz not null default now()
    )
  `);
  const appliedNames: string[] = [];
  const files = orderedMigrationNames(await fs.readdir(migrationsDir));
  for (const name of files) {
    const sql = await fs.readFile(path.join(migrationsDir, name), 'utf8');
    const client = await pool.connect();
    try {
      await client.query('begin');
      await client.query(`select pg_advisory_xact_lock(hashtext('lover-schema-migrations'))`);
      const applied = await client.query(`select 1 from schema_migrations where name = $1`, [name]);
      if (!applied.rowCount) {
        await client.query(sql);
        await client.query(`insert into schema_migrations(name) values ($1)`, [name]);
        appliedNames.push(name);
      }
      await client.query('commit');
    } catch (error) {
      await client.query('rollback');
      throw error;
    } finally {
      client.release();
    }
  }
  return appliedNames;
}
