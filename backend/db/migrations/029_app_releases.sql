-- 三个客户端各自的安装包版本。同一平台同时只有一个已发布版本。

create table if not exists app_releases (
  id uuid primary key default gen_random_uuid(),
  platform text not null check (platform in ('android', 'harmony', 'ios')),
  version_name text not null,
  version_code integer not null check (version_code > 0),
  notes text not null default '',
  force_update boolean not null default false,
  store_url text not null default '',
  object_key text,
  file_name text not null default '',
  file_size bigint not null default 0,
  file_sha256 text not null default '',
  status text not null default 'draft' check (status in ('draft', 'published', 'archived')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (platform, version_code)
);

create unique index if not exists app_releases_one_published
  on app_releases (platform)
  where status = 'published';
