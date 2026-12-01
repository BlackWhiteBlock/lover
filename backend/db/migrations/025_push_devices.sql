-- 极光 RegistrationID。一台设备一行，换账号登录时改挂到新用户。
create table if not exists push_devices (
  registration_id varchar(128) primary key,
  user_id uuid not null references users(id) on delete cascade,
  platform varchar(16) not null check (platform in ('android', 'harmony')),
  updated_at timestamptz not null default now()
);

create index if not exists push_devices_user_idx on push_devices (user_id);
