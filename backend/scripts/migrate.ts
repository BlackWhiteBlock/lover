import path from 'node:path';
import dotenv from 'dotenv';
import pg from 'pg';
import { applyMigrations } from '../src/migrate-runner.js';

dotenv.config({ override: true });

const databaseUrl = process.env.DATABASE_URL ?? 'postgres://postgres:postgres@localhost:5432/lover';
const migrationsDir = path.resolve(process.cwd(), 'db/migrations');
const pool = new pg.Pool({ connectionString: databaseUrl });

try {
  const applied = await applyMigrations(pool, migrationsDir);
  for (const name of applied) console.info(`Applied ${name}`);
} finally {
  await pool.end();
}
