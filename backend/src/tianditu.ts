import type { Config } from './config.js';

export type HereAddress = {
  city: string;
  detail: string;
};

function textOf(value: unknown) {
  if (typeof value !== 'string') return '';
  const trimmed = value.trim();
  if (!trimmed || trimmed === '[]') return '';
  return trimmed;
}

/** 天地图逆地理结果收成「区 + 乡镇 + 路 + 门牌」。坐标不留在这里。 */
export function parseTiandituAddress(body: unknown): HereAddress | null {
  if (!body || typeof body !== 'object') return null;
  if (textOf((body as { status?: unknown }).status) !== '0') return null;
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
  const pieces = [county, town, road, number].filter((item, index, all) => item.length > 0 && all.indexOf(item) === index);
  let detail = pieces.join('');
  if (!detail) detail = textOf((result as { formatted_address?: unknown }).formatted_address);
  for (const prefix of [province, city, '南京市', '南京']) {
    if (prefix && detail.startsWith(prefix)) detail = detail.slice(prefix.length);
  }
  detail = detail.replace(/\s+/g, '');
  if (!detail) return null;
  return { city, detail };
}

export async function reverseGeocodeHere(
  config: Config,
  latitude: number,
  longitude: number,
): Promise<HereAddress | null> {
  const tk = config.tianditu.tk;
  if (!tk) return null;
  const url = new URL('https://api.tianditu.gov.cn/geocoder');
  url.searchParams.set('postStr', JSON.stringify({ lon: longitude, lat: latitude, ver: 1 }));
  url.searchParams.set('type', 'geocode');
  url.searchParams.set('tk', tk);
  const response = await fetch(url, { signal: AbortSignal.timeout(5000) });
  if (!response.ok) return null;
  return parseTiandituAddress(await response.json());
}
