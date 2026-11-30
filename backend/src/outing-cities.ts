import type { Database } from './db.js';

export type OutingCityCatalogItem = {
  city: string;
  areas: string[];
};

/** 首批城市。新城市由批量导入写入 outing_cities，不再改这个列表。 */
export const initialOutingCities: OutingCityCatalogItem[] = [
  {
    city: '南京',
    areas: [
      '玄武区',
      '秦淮区',
      '建邺区',
      '鼓楼区',
      '浦口区',
      '栖霞区',
      '雨花台区',
      '江宁区',
      '六合区',
      '溧水区',
      '高淳区',
    ],
  },
];

export async function listOutingCities(db: Database): Promise<OutingCityCatalogItem[]> {
  const rows = await db.query<{ city: string; area: string | null }>(
    `select c.name as city, a.name as area
     from outing_cities c
     left join outing_city_areas a on a.city_id = c.id
     order by c.sort_order asc, c.name asc, a.sort_order asc, a.name asc`,
  );
  const cities: OutingCityCatalogItem[] = [];
  for (const row of rows.rows) {
    let item = cities.find((entry) => entry.city === row.city);
    if (!item) {
      item = { city: row.city, areas: [] };
      cities.push(item);
    }
    if (row.area) item.areas.push(row.area);
  }
  return cities;
}

export async function hasOutingCityArea(db: Database, city: string, area: string) {
  const found = await db.query(
    `select 1
     from outing_city_areas a
     join outing_cities c on c.id = a.city_id
     where c.name = $1 and a.name = $2`,
    [city, area],
  );
  return Boolean(found.rowCount);
}

export async function ensureOutingCityArea(db: Database, city: string, area: string) {
  const saved = await db.query<{ id: string }>(
    `insert into outing_cities(name, sort_order)
     select $1, coalesce(max(sort_order), 0) + 1 from outing_cities
     on conflict (name) do update set name = excluded.name
     returning id`,
    [city],
  );
  const cityId = saved.rows[0]?.id;
  if (!cityId) return;
  await db.query(
    `insert into outing_city_areas(city_id, name, sort_order)
     select $1, $2, coalesce(max(sort_order), 0) + 1
     from outing_city_areas
     where city_id = $1
     on conflict (city_id, name) do nothing`,
    [cityId, area],
  );
}
