-- 后台可关闭审核账号的固定验证码。默认保持现有行为：打开。
create table if not exists review_login (
  id boolean primary key default true check (id),
  enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

insert into review_login(id, enabled) values (true, true) on conflict (id) do nothing;

-- 同一手机号连续输错验证码后暂时不能再试。
create table if not exists sms_login_guards (
  phone varchar(20) primary key,
  failures int not null default 0 check (failures >= 0),
  locked_until timestamptz,
  updated_at timestamptz not null default now()
);
