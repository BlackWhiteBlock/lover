import type { Config } from './config.js';
import { createDatabase } from './db.js';
import { geocodePlaceAddress } from './tianditu.js';

/** 给有地址、还没有坐标的景点补一次天地图查询。已有坐标的不覆盖。 */
export async function fillOutingPlaceCoordinates(config: Config) {
  if (config.env === 'test' || !config.tianditu.tk) return 0;
  const db = createDatabase(config);
  try {
    const rows = await db.query<{ id: string; city: string; area: string; address: string }>(
      `select id, city, area, address
       from outing_places
       where address <> '' and (latitude is null or longitude is null)
       order by created_at asc
       limit 200`,
    );
    let filled = 0;
    for (const row of rows.rows) {
      const point = await geocodePlaceAddress(config, row.city, row.area, row.address).catch(() => null);
      if (!point) continue;
      const updated = await db.query(
        `update outing_places
         set latitude = $2, longitude = $3
         where id = $1 and (latitude is null or longitude is null)`,
        [row.id, point.latitude, point.longitude],
      );
      if (updated.rowCount) filled += 1;
    }
    return filled;
  } finally {
    await db.close();
  }
}
