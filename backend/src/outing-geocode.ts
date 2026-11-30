import type { Config } from './config.js';
import type { Database } from './db.js';

const PI = Math.PI;
const AXIS = 6378245.0;
const ECCENTRICITY = 0.00669342162296594323;

export type PlacePoint = {
  latitude: number;
  longitude: number;
};

/** 高德返回国测局坐标。手机定位是国际经纬度，入库前换算，1 公里才不会系统性偏出几百米。 */
export type HereAddress = {
  city: string;
  detail: string;
};

export function gcj02ToWgs84(latitude: number, longitude: number): PlacePoint {
  if (outsideChina(latitude, longitude)) return { latitude, longitude };
  const { latitudeOffset, longitudeOffset } = chinaOffset(latitude, longitude);
  return {
    latitude: roundCoordinate(latitude - latitudeOffset),
    longitude: roundCoordinate(longitude - longitudeOffset),
  };
}

/** 手机卫星是国际坐标。高德逆地理编码要国测局坐标。 */
export function wgs84ToGcj02(latitude: number, longitude: number): PlacePoint {
  if (outsideChina(latitude, longitude)) return { latitude, longitude };
  const { latitudeOffset, longitudeOffset } = chinaOffset(latitude, longitude);
  return {
    latitude: roundCoordinate(latitude + latitudeOffset),
    longitude: roundCoordinate(longitude + longitudeOffset),
  };
}

function chinaOffset(latitude: number, longitude: number) {
  const deltaLatitude = offsetLatitude(longitude - 105, latitude - 35);
  const deltaLongitude = offsetLongitude(longitude - 105, latitude - 35);
  const radian = latitude / 180 * PI;
  const magic = 1 - ECCENTRICITY * Math.sin(radian) ** 2;
  const sqrtMagic = Math.sqrt(magic);
  return {
    latitudeOffset: (deltaLatitude * 180) / ((AXIS * (1 - ECCENTRICITY)) / (magic * sqrtMagic) * PI),
    longitudeOffset: (deltaLongitude * 180) / (AXIS / sqrtMagic * Math.cos(radian) * PI),
  };
}

export function parseAmapLocation(body: unknown): PlacePoint | null {
  if (!body || typeof body !== 'object') return null;
  const status = (body as { status?: unknown }).status;
  const geocodes = (body as { geocodes?: unknown }).geocodes;
  if (status !== '1' || !Array.isArray(geocodes)) return null;
  const location = (geocodes[0] as { location?: unknown } | undefined)?.location;
  if (typeof location !== 'string') return null;
  const [longitudeText, latitudeText] = location.split(',');
  const longitude = Number(longitudeText);
  const latitude = Number(latitudeText);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) return null;
  return gcj02ToWgs84(latitude, longitude);
}

export function parseAmapRegeo(body: unknown): HereAddress | null {
  if (!body || typeof body !== 'object') return null;
  if ((body as { status?: unknown }).status !== '1') return null;
  const regeocode = (body as { regeocode?: unknown }).regeocode;
  if (!regeocode || typeof regeocode !== 'object') return null;
  const component = (regeocode as { addressComponent?: unknown }).addressComponent;
  if (!component || typeof component !== 'object') return null;
  const fields = component as {
    province?: unknown;
    city?: unknown;
    district?: unknown;
    township?: unknown;
    streetNumber?: { street?: unknown; number?: unknown };
  };
  const city = textOf(fields.city) || textOf(fields.province);
  const streetNumber = fields.streetNumber ?? {};
  const parts = [textOf(fields.district), textOf(fields.township), textOf(streetNumber.street), textOf(streetNumber.number)]
    .filter((part, index, all) => part.length > 0 && all.indexOf(part) === index)
    .filter((part) => part !== city && part !== city.replace(/市$/, ''));
  let detail = parts.join('');
  if (!detail) {
    const formatted = textOf((regeocode as { formatted_address?: unknown }).formatted_address);
    detail = detailAfterCity(formatted, city);
  }
  if (!city && !detail) return null;
  return { city, detail };
}

export async function reverseGeocodePoint(
  config: Config,
  latitude: number,
  longitude: number,
): Promise<HereAddress | null> {
  const key = config.amap.webKey;
  if (!key) return null;
  const point = wgs84ToGcj02(latitude, longitude);
  const url = new URL('https://restapi.amap.com/v3/geocode/regeo');
  url.searchParams.set('key', key);
  url.searchParams.set('location', `${point.longitude},${point.latitude}`);
  url.searchParams.set('extensions', 'base');
  url.searchParams.set('radius', '50');
  const response = await fetch(url, { signal: AbortSignal.timeout(8000) });
  if (!response.ok) return null;
  return parseAmapRegeo(await response.json());
}

function textOf(value: unknown): string {
  return typeof value === 'string' ? value.trim() : '';
}

function detailAfterCity(line: string, city: string): string {
  if (!line) return '';
  if (city && line.includes(city)) return line.slice(line.indexOf(city) + city.length).trim();
  const mark = line.indexOf('市');
  if (mark >= 0 && mark < 12) return line.slice(mark + 1).trim();
  return '';
}

export async function geocodeOutingAddress(
  config: Config,
  city: string,
  address: string,
): Promise<PlacePoint | null> {
  const key = config.amap.webKey;
  const query = address.trim();
  if (!key || !query) return null;
  const url = new URL('https://restapi.amap.com/v3/geocode/geo');
  url.searchParams.set('key', key);
  url.searchParams.set('address', query);
  url.searchParams.set('city', city.trim());
  const response = await fetch(url, { signal: AbortSignal.timeout(8000) });
  if (!response.ok) return null;
  return parseAmapLocation(await response.json());
}

export async function backfillOutingPlaceCoordinates(config: Config) {
  if (config.env === 'test' || !config.amap.webKey) return 0;
  const { createDatabase } = await import('./db.js');
  const db = createDatabase(config);
  try {
    return await geocodeMissingPlaces(config, db);
  } finally {
    await db.close();
  }
}

export async function geocodeMissingPlaces(config: Config, db: Database) {
  if (!config.amap.webKey) return 0;
  const rows = await db.query<{ id: string; city: string; address: string }>(
    `select id, city, address
     from outing_places
     where latitude is null and address <> ''
     order by sort_order asc, name asc`,
  );
  let updated = 0;
  for (const row of rows.rows) {
    const point = await geocodeOutingAddress(config, row.city, row.address).catch(() => null);
    if (point) {
      const saved = await db.query(
        `update outing_places set latitude = $2, longitude = $3 where id = $1 and latitude is null`,
        [row.id, point.latitude, point.longitude],
      );
      if (saved.rowCount) updated += 1;
    }
    await delay(200);
  }
  return updated;
}

function outsideChina(latitude: number, longitude: number) {
  return longitude < 72.004 || longitude > 137.8347 || latitude < 0.8293 || latitude > 55.8271;
}

function offsetLatitude(x: number, y: number) {
  let value = -100 + 2 * x + 3 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * Math.sqrt(Math.abs(x));
  value += (20 * Math.sin(6 * x * PI) + 20 * Math.sin(2 * x * PI)) * 2 / 3;
  value += (20 * Math.sin(y * PI) + 40 * Math.sin(y / 3 * PI)) * 2 / 3;
  value += (160 * Math.sin(y / 12 * PI) + 320 * Math.sin(y * PI / 30)) * 2 / 3;
  return value;
}

function offsetLongitude(x: number, y: number) {
  let value = 300 + x + 2 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * Math.sqrt(Math.abs(x));
  value += (20 * Math.sin(6 * x * PI) + 20 * Math.sin(2 * x * PI)) * 2 / 3;
  value += (20 * Math.sin(x * PI) + 40 * Math.sin(x / 3 * PI)) * 2 / 3;
  value += (150 * Math.sin(x / 12 * PI) + 300 * Math.sin(x / 30 * PI)) * 2 / 3;
  return value;
}

function roundCoordinate(value: number) {
  return Math.round(value * 1e6) / 1e6;
}

function delay(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
