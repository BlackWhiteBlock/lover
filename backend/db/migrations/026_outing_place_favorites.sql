-- 一对关系共用的喜欢地点。完成一次去哪玩的时光后才能收藏。

create table if not exists outing_place_favorites (
  couple_link_id uuid not null references couple_links(id) on delete cascade,
  place_id uuid not null references outing_places(id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (couple_link_id, place_id)
);

create index if not exists outing_place_favorites_link_idx
  on outing_place_favorites(couple_link_id, created_at desc);
