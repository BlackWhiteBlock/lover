import type { Config } from './config.js';

export type HereAddress = {
  city: string;
  detail: string;
};

export type PlacePoint = {
  latitude: number;
  longitude: number;
};

function textOf(value: unknown) {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  if (!trimmed || trimmed === '[]') return '';
  return trimmed;
}

/** 天地图成功状态有时是字符串 "0"，有时是数字 0。 */
function statusText(value: unknown) {
  if (typeof value === 'number' && Number.isFinite(value)) return String(Math.trunc(value));
  return textOf(value);
}

function geocodeSucceeded(body: unknown) {
  if (!body || typeof body !== 'object') return false;
  return statusText((body as { status?: unknown }).status) === '0';
}

function namedCity(city: string, province: string): string {
  if (!city || city === '市辖区') return province;
  const municipality = /^(北京市|上海市|天津市|重庆市)/.exec(city);
  if (municipality?.[1]) return municipality[1];
  return city;
}

/** 天地图逆地理结果收成「区 + 乡镇 + 路 + 门牌」。坐标不留在这里。 */
export function parseTiandituAddress(body: unknown): HereAddress | null {
  if (!geocodeSucceeded(body)) return null;
  const result = (body as { result?: unknown }).result;
  if (!result || typeof result !== 'object') return null;
  const component = (result as { addressComponent?: unknown }).addressComponent;
  const part = component && typeof component === 'object'
    ? component as Record<string, unknown>
    : {};
  const province = textOf(part.province);
  const city = textOf(part.city);
  const county = textOf(part.county);
  const town = textOf(part.town);
  const road = textOf(part.road);
  const number = textOf(part.address);
  const named = namedCity(city, province);
  const pieces = [county, town, road, number].filter((item, index, all) => item.length > 0 && all.indexOf(item) === index);
  let detail = pieces.join('');
  if (!detail) detail = textOf((result as { formatted_address?: unknown }).formatted_address);
  for (const prefix of [province, city, named, '南京市', '南京']) {
    if (prefix && detail.startsWith(prefix)) detail = detail.slice(prefix.length);
  }
  detail = detail.replace(/\s+/g, '');
  if (!detail) return null;
  return { city: named, detail };
}

type HereLog = {
  info(obj: Record<string, unknown>, msg?: string): void;
  warn(obj: Record<string, unknown>, msg?: string): void;
};

function roundCoord(value: number) {
  return Math.round(value * 1e4) / 1e4;
}

/** 逆地理。失败时记原因后返回 null，不把天地图钥匙写进日志。 */
export async function reverseGeocodeHere(
  config: Config,
  latitude: number,
  longitude: number,
  log?: HereLog,
): Promise<HereAddress | null> {
  const tk = config.tianditu.tk;
  const point = {
    latitude: roundCoord(latitude),
    longitude: roundCoord(longitude),
    tkLen: tk.length,
  };
  if (!tk) {
    log?.warn(point, 'outing here skipped, tk empty');
    return null;
  }
  const url = new URL('https://api.tianditu.gov.cn/geocoder');
  url.searchParams.set('postStr', JSON.stringify({ lon: longitude, lat: latitude, ver: 1 }));
  url.searchParams.set('type', 'geocode');
  url.searchParams.set('tk', tk);
  let response: Response;
  try {
    response = await fetch(url, { signal: AbortSignal.timeout(5000) });
  } catch (error) {
    log?.warn({
      ...point,
      err: error instanceof Error ? error.message : String(error),
    }, 'outing here request failed');
    return null;
  }
  const raw = await response.text();
  const excerpt = raw.replace(/\s+/g, ' ').trim().slice(0, 180);
  if (!response.ok) {
    log?.warn({ ...point, httpStatus: response.status, body: excerpt }, 'outing here http error');
    return null;
  }
  let body: unknown;
  try {
    body = JSON.parse(raw) as unknown;
  } catch {
    log?.warn({ ...point, body: excerpt }, 'outing here not json');
    return null;
  }
  const record = body && typeof body === 'object' ? body as { status?: unknown; msg?: unknown } : {};
  const address = parseTiandituAddress(body);
  if (!address) {
    log?.warn({
      ...point,
      tiandituStatus: statusText(record.status),
      msg: textOf(record.msg),
      body: excerpt,
    }, 'outing here empty');
    return null;
  }
  log?.info({ ...point, city: address.city, detail: address.detail }, 'outing here ok');
  return address;
}

/** 城市、区域、地址拼成天地图地理编码用的国内地址。地址本身已含城市时不再重复。 */
export function placeGeocodeKeyword(city: string, area: string, address: string) {
  const street = address.trim().replace(/\s+/g, '');
  if (!street) return '';
  const cityName = city.trim();
  const cityLabel = /(?:市|州|盟)$|地区$/.test(cityName) ? cityName : `${cityName}市`;
  const district = area.trim();
  if (street.startsWith(cityLabel) || (cityName.length > 0 && street.startsWith(cityName))) return street;
  if (district.length > 0 && street.startsWith(district)) return `${cityLabel}${street}`;
  return `${cityLabel}${district}${street}`;
}

export function parseTiandituPoint(body: unknown): PlacePoint | null {
  if (!geocodeSucceeded(body)) return null;
  const location = (body as { location?: unknown }).location;
  if (!location || typeof location !== 'object') return null;
  const latitude = Number((location as { lat?: unknown }).lat);
  const longitude = Number((location as { lon?: unknown }).lon);
  if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90) return null;
  if (!Number.isFinite(longitude) || longitude < -180 || longitude > 180) return null;
  return {
    latitude: Math.round(latitude * 1e6) / 1e6,
    longitude: Math.round(longitude * 1e6) / 1e6,
  };
}

/** 把景点地址换成坐标。钥匙为空、地址为空或查询失败时返回 null，不抛错。 */
export async function geocodePlaceAddress(
  config: Config,
  city: string,
  area: string,
  address: string,
): Promise<PlacePoint | null> {
  const keyWord = placeGeocodeKeyword(city, area, address);
  const tk = config.tianditu.tk;
  if (!tk || !keyWord) return null;
  const url = new URL('https://api.tianditu.gov.cn/geocoder');
  url.searchParams.set('ds', JSON.stringify({ keyWord }));
  url.searchParams.set('tk', tk);
  const response = await fetch(url, { signal: AbortSignal.timeout(5000) });
  if (!response.ok) return null;
  return parseTiandituPoint(await response.json());
}
