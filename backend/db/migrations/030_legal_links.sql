-- 隐私政策和用户协议的打开地址。空着时沿用接口上原来的协议页。

create table if not exists legal_links (
  id boolean primary key default true check (id),
  privacy_url text not null default '',
  terms_url text not null default '',
  updated_at timestamptz not null default now()
);

insert into legal_links(id) values (true) on conflict (id) do nothing;
