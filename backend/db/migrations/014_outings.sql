-- 去哪儿玩：城市地点清单、情侣邀约，以及时光上来源标记。
-- 未完成的邀约时光允许暂时没有照片；完成后仍保留 origin = outing，便于双方编辑。

create table if not exists outing_places (
  id uuid primary key default gen_random_uuid(),
  city varchar(40) not null,
  name varchar(80) not null,
  blurb varchar(160) not null,
  area varchar(80) not null,
  sort_order int not null,
  active boolean not null default true
);

create index if not exists outing_places_city_active_idx
  on outing_places(city, sort_order)
  where active;

insert into outing_places (city, name, blurb, area, sort_order)
select * from (values
  ('南京', '玄武湖环湖', '沿湖慢慢走，看水就够。', '玄武区', 1),
  ('南京', '颐和路公馆区', '梧桐荫里的安静街道。', '鼓楼区', 2),
  ('南京', '台城', '城墙上吹一会儿风。', '玄武区', 3),
  ('南京', '清凉山', '树荫密，适合待一个下午。', '鼓楼区', 4),
  ('南京', '莫愁湖', '湖面平，人不多的时候刚刚好。', '建邺区', 5),
  ('南京', '老门东', '老街巷里随便拐几个弯。', '秦淮区', 6)
) as seed(city, name, blurb, area, sort_order)
where not exists (select 1 from outing_places);

alter table media_items
  add column if not exists origin varchar(16) not null default 'upload'
    check (origin in ('upload', 'outing')),
  add column if not exists outing_completed_at timestamptz;

create table if not exists outing_invites (
  id uuid primary key default gen_random_uuid(),
  couple_link_id uuid not null references couple_links(id) on delete cascade,
  initiator_id uuid not null references users(id) on delete restrict,
  recipient_id uuid not null references users(id) on delete restrict,
  place_id uuid not null references outing_places(id) on delete restrict,
  status varchar(16) not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  media_item_id uuid references media_items(id) on delete set null,
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  check (initiator_id <> recipient_id)
);

create unique index if not exists outing_invites_one_pending_idx
  on outing_invites(couple_link_id)
  where status = 'pending';

create index if not exists outing_invites_link_status_idx
  on outing_invites(couple_link_id, status, created_at desc);
