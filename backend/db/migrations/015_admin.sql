-- 内部运营后台：独立管理员账号，以及 App 用户封禁标记。
-- 后台不读取情书正文、时光说明或媒体地址。

alter table users
  add column if not exists disabled_at timestamptz;

create table if not exists admin_users (
  id uuid primary key default gen_random_uuid(),
  username varchar(40) not null unique,
  password_hash text not null,
  display_name varchar(40) not null,
  disabled_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists admin_sessions (
  id uuid primary key default gen_random_uuid(),
  admin_user_id uuid not null references admin_users(id) on delete cascade,
  token_hash char(64) not null unique,
  expires_at timestamptz not null,
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists admin_sessions_user_idx
  on admin_sessions(admin_user_id);

create table if not exists admin_audit_logs (
  id uuid primary key default gen_random_uuid(),
  admin_user_id uuid not null references admin_users(id) on delete restrict,
  action varchar(40) not null,
  target_type varchar(40) not null,
  target_id varchar(80) not null,
  summary varchar(200) not null default '',
  created_at timestamptz not null default now()
);

create index if not exists admin_audit_logs_created_idx
  on admin_audit_logs(created_at desc);
