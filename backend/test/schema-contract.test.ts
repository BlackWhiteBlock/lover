import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import test from 'node:test';
import { orderedMigrationNames } from '../src/migrations.js';

const root = path.resolve(import.meta.dirname, '..');

test('schema manifest references every migration in execution order', async () => {
  const migrations = orderedMigrationNames(await fs.readdir(path.join(root, 'db/migrations')));
  const manifest = await fs.readFile(path.join(root, 'db/schema.sql'), 'utf8');
  const referenced = [...manifest.matchAll(/^\\ir migrations\/(\S+)$/gm)].map((match) => match[1]);
  assert.deepEqual(referenced, migrations);
});

test('reset script covers every application table', async () => {
  const migrationNames = orderedMigrationNames(await fs.readdir(path.join(root, 'db/migrations')));
  const migrationSql = (await Promise.all(
    migrationNames.map((name) => fs.readFile(path.join(root, 'db/migrations', name), 'utf8')),
  )).join('\n');
  const applicationTables = [...migrationSql.matchAll(/create table(?: if not exists)?\s+([a-z_]+)/gi)]
    .map((match) => match[1]!)
    .filter((name) => !new RegExp(`drop table if exists\\s+${name}\\b`, 'i').test(migrationSql))
    .filter((name) => name !== 'schema_migrations')
    .sort();
  const resetSql = await fs.readFile(path.join(root, 'scripts/reset-test-data.sql'), 'utf8');
  const truncateBlock = resetSql.match(/TRUNCATE TABLE([\s\S]*?)RESTART IDENTITY/i)?.[1] ?? '';
  const resetTables = truncateBlock.split(',').map((entry) => entry.trim()).filter(Boolean).sort();
  assert.deepEqual(resetTables, applicationTables);
});

test('orphan cleanup selects the schema ready status', async () => {
  const cleanup = await fs.readFile(path.join(root, 'scripts/cleanup-orphan-assets.ts'), 'utf8');
  assert.match(cleanup, /ma\.status = 'ready'/);
  assert.doesNotMatch(cleanup, /ma\.status = 'completed'/);
});

test('media creation keys are unique per uploader and survive media deletion', async () => {
  const sql = await fs.readFile(path.join(root, 'db/migrations/042_media_create_idempotency.sql'), 'utf8');
  assert.match(sql, /primary key \(uploader_id, idempotency_key\)/i);
  assert.match(sql, /references media_items\(id\) on delete set null/i);
  assert.match(sql, /references users\(id\) on delete cascade/i);
});
