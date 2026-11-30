-- 城市和区域可随批量导入增加。手动编辑地点时的下拉读这张表。

create table if not exists outing_cities (
  id uuid primary key default gen_random_uuid(),
  name varchar(40) not null unique,
  sort_order int not null default 0
);

create table if not exists outing_city_areas (
  id uuid primary key default gen_random_uuid(),
  city_id uuid not null references outing_cities(id) on delete cascade,
  name varchar(80) not null,
  sort_order int not null default 0,
  unique (city_id, name)
);

insert into outing_cities (name, sort_order)
select '南京', 1
where not exists (select 1 from outing_cities where name = '南京');

insert into outing_city_areas (city_id, name, sort_order)
select city.id, area.name, area.sort_order
from outing_cities city
cross join (values
  ('玄武区', 1),
  ('秦淮区', 2),
  ('建邺区', 3),
  ('鼓楼区', 4),
  ('浦口区', 5),
  ('栖霞区', 6),
  ('雨花台区', 7),
  ('江宁区', 8),
  ('六合区', 9),
  ('溧水区', 10),
  ('高淳区', 11)
) as area(name, sort_order)
where city.name = '南京'
  and not exists (
    select 1 from outing_city_areas existing
    where existing.city_id = city.id and existing.name = area.name
  );
