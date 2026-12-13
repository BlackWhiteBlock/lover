-- 七牛增量审核回调。pass 记为 recorded，block/review 等记为 pending，等管理员下架或标误报。

create table if not exists qiniu_censor_records (
  id uuid primary key default gen_random_uuid(),
  qiniu_task_id text not null unique,
  input_bucket text not null default '',
  input_key text not null,
  code integer not null,
  suggestion text not null check (suggestion in ('pass', 'review', 'block', 'error', 'unknown')),
  disabled_by_qiniu boolean not null default false,
  scenes jsonb not null default '[]'::jsonb,
  raw jsonb not null,
  asset_id uuid references media_assets(id) on delete set null,
  owner_id uuid references users(id) on delete set null,
  usages text[] not null default '{}',
  handle_status text not null check (handle_status in ('pending', 'recorded', 'taken_down', 'dismissed')),
  handled_at timestamptz,
  handled_by uuid references admin_users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists qiniu_censor_records_pending_idx
  on qiniu_censor_records(created_at desc)
  where handle_status = 'pending';
