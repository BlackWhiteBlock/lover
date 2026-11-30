-- 景点类型单独维护。App 的筛选和后台下拉都读这张表。

create table if not exists outing_place_categories (
  id uuid primary key default gen_random_uuid(),
  name varchar(40) not null unique,
  sort_order int not null default 0,
  active boolean not null default true
);

insert into outing_place_categories (name, sort_order)
select name, sort_order
from (values
  ('经典必游', 1),
  ('历史人文', 2),
  ('山水风光', 3),
  ('城市烟火与街区', 4),
  ('市区公园与寺庙', 5),
  ('近郊古村与田园', 6)
) as seed(name, sort_order)
where not exists (
  select 1 from outing_place_categories existing where existing.name = seed.name
);

insert into outing_place_categories (name, sort_order)
select distinct place.category, 100
from outing_places place
where place.category <> ''
  and not exists (
    select 1 from outing_place_categories existing where existing.name = place.category
  );
