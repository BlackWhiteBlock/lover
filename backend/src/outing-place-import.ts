import { randomBytes } from 'node:crypto';
import ExcelJS from 'exceljs';
import JSZip from 'jszip';
import type { Database } from './db.js';
import { badRequest } from './errors.js';
import { ensureOutingCityArea } from './outing-cities.js';
import { assertSafeObjectKey } from './storage/object-key.js';

const MAX_ZIP_BYTES = 200 * 1024 * 1024;
const MAX_ROWS = 250;
const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
const COLUMNS = ['城市', '地点', '类型', '区域', '地址', '一句话', '排序', '上架', '图片'] as const;
const NOTE_COLUMN = '备注';
const MAX_NOTE_LENGTH = 1000;

export type PlaceImportStatus = 'create' | 'skip' | 'error' | 'created' | 'image_failed';

export type PlaceImportRow = {
  row: number;
  city: string;
  name: string;
  category: string;
  area: string;
  address: string;
  blurb: string;
  note: string;
  sortOrder: number;
  active: boolean;
  imageName: string;
  status: PlaceImportStatus;
  message: string;
};

export type PlaceImportReport = {
  rows: PlaceImportRow[];
  summary: {
    create: number;
    skip: number;
    error: number;
    created: number;
    imageFailed: number;
  };
};

type StoredImage = {
  body: Buffer;
  mime: string;
  warning: string;
};

type DraftRow = PlaceImportRow & {
  image?: StoredImage;
};

const ASPECT = 16 / 9;

export async function buildPlaceImportTemplate() {
  const workbook = new ExcelJS.Workbook();
  const sheet = workbook.addWorksheet('地点');
  sheet.addRow([...COLUMNS, NOTE_COLUMN]);
  sheet.addRow(['南京', '玄武湖', '经典必游', '玄武区', '玄武巷1号', '沿湖走走', 1, '', '01_玄武湖.jpg', '景区周一闭馆，入园需要预约']);
  sheet.getRow(1).font = { bold: true };
  sheet.columns.forEach((column) => {
    column.width = 18;
  });
  const buffer = await workbook.xlsx.writeBuffer();
  return Buffer.from(buffer);
}

export async function previewPlaceImport(db: Database, zip: Buffer): Promise<PlaceImportReport> {
  const parsed = await parsePlaceImportZip(zip);
  const existing = await loadExistingKeys(db, parsed.rows);
  return report(classifyRows(parsed.rows, existing));
}

export type PlaceLocator = (
  city: string,
  area: string,
  address: string,
) => Promise<{ latitude: number; longitude: number } | null>;

export async function confirmPlaceImport(
  db: Database,
  zip: Buffer,
  storeImage: (objectKey: string, body: Buffer, mime: string) => Promise<void>,
  locate?: PlaceLocator,
  onProgress?: (done: number, total: number) => void,
): Promise<PlaceImportReport> {
  const parsed = await parsePlaceImportZip(zip);
  const existing = await loadExistingKeys(db, parsed.rows);
  const rows = classifyRows(parsed.rows, existing);
  onProgress?.(0, rows.length);
  let finished = 0;
  for (const row of rows) {
    try {
    if (row.status === 'skip' && row.note) {
      try {
        await db.query(
          `update outing_places set note = $3 where city = $1 and name = $2`,
          [row.city, row.name, row.note],
        );
        row.message = '同一城市已有同名地点，备注已更新';
      } catch {
        row.status = 'error';
        row.message = '备注保存失败';
      }
      continue;
    }
    if (row.status !== 'create') continue;
    const draft = parsed.rows.find((item) => item.row === row.row);
    try {
      await ensureOutingCityArea(db, row.city, row.area);
      await ensureCategory(db, row.category);
      const created = await db.query<{ id: string }>(
        `insert into outing_places(city, name, blurb, note, area, address, category, sort_order, active)
         values ($1, $2, $3, $4, $5, $6, $7, $8, $9)
         returning id`,
        [row.city, row.name, row.blurb, row.note, row.area, row.address, row.category, row.sortOrder, row.active],
      );
      const id = created.rows[0]?.id;
      if (!id) {
        row.status = 'error';
        row.message = '地点保存失败';
        continue;
      }
      let imageFailed = !draft?.image;
      if (draft?.image) {
        try {
          const extension = draft.image.mime === 'image/png'
            ? 'png'
            : draft.image.mime === 'image/webp'
              ? 'webp'
              : 'jpg';
          const objectKey = assertSafeObjectKey(
            `outing-places/${id}/${randomBytes(12).toString('hex')}.${extension}`,
          );
          await storeImage(objectKey, draft.image.body, draft.image.mime);
          await db.query(
            `update outing_places set image_key = $2, image_mime = $3 where id = $1`,
            [id, objectKey, draft.image.mime],
          );
        } catch {
          imageFailed = true;
        }
      }
      if (imageFailed) {
        row.status = 'image_failed';
        row.message = '地点已导入，图片失败';
      } else {
        row.status = 'created';
        row.message = draft?.image?.warning ? `已导入。${draft.image.warning}` : '已导入';
      }
      if (locate && row.address.trim()) {
        const point = await locate(row.city, row.area, row.address).catch(() => null);
        if (point) {
          await db.query(
            `update outing_places set latitude = $2, longitude = $3 where id = $1`,
            [id, point.latitude, point.longitude],
          );
        } else {
          row.message = `${row.message}，地址未查到坐标`;
        }
      }
    } catch {
      row.status = 'error';
      row.message = '地点保存失败';
    }
    } finally {
      finished += 1;
      onProgress?.(finished, rows.length);
    }
  }
  return report(rows);
}

async function parsePlaceImportZip(zip: Buffer) {
  if (zip.length > MAX_ZIP_BYTES) throw badRequest('ZIP_TOO_LARGE', '压缩包不能超过 200MB');
  let archive: JSZip;
  try {
    archive = await JSZip.loadAsync(zip);
  } catch {
    throw badRequest('ZIP_INVALID', '压缩包无法打开');
  }
  const entries = Object.values(archive.files).filter((file) => !file.dir && !unsafeZipPath(file.name));
  const workbookEntry = entries.find((file) => zipPath(file.name) === '地点.xlsx')
    ?? entries.find((file) => zipPath(file.name).endsWith('/地点.xlsx'));
  if (!workbookEntry) throw badRequest('ZIP_FORMAT', '压缩包里需要有「地点.xlsx」');
  const workbookPath = zipPath(workbookEntry.name);
  const root = workbookPath.includes('/') ? workbookPath.slice(0, workbookPath.lastIndexOf('/') + 1) : '';
  const images = new Map<string, Buffer>();
  for (const file of entries) {
    const name = zipPath(file.name);
    if (!name.startsWith(`${root}images/`)) continue;
    const base = name.slice(`${root}images/`.length).split('/').pop() ?? '';
    if (!base || base.startsWith('.') || base === 'Thumbs.db') continue;
    if (!images.has(base)) images.set(base, await file.async('nodebuffer'));
  }
  const workbook = new ExcelJS.Workbook();
  await workbook.xlsx.load(await workbookEntry.async('nodebuffer') as unknown as ExcelJS.Buffer);
  const sheet = workbook.getWorksheet('地点') ?? workbook.worksheets[0];
  if (!sheet) throw badRequest('BAD_TEMPLATE', '表格是空的');
  const header = new Map<string, number>();
  sheet.getRow(1).eachCell((cell, column) => {
    const name = cellText(cell);
    if ((COLUMNS as readonly string[]).includes(name) || name === NOTE_COLUMN) header.set(name, column);
  });
  const missing = COLUMNS.filter((name) => !header.has(name));
  if (missing.length) throw badRequest('BAD_TEMPLATE', `表格缺少列：${missing.join('、')}`);
  const noteColumn = header.get(NOTE_COLUMN);
  const rows: DraftRow[] = [];
  const last = Math.min(sheet.rowCount, MAX_ROWS + 50);
  for (let index = 2; index <= last; index += 1) {
    const line = sheet.getRow(index);
    const values = Object.fromEntries(COLUMNS.map((name) => [name, cellText(line.getCell(header.get(name)!))])) as Record<(typeof COLUMNS)[number], string>;
    const note = noteColumn ? cellText(line.getCell(noteColumn)) : '';
    if (COLUMNS.every((name) => !values[name]) && !note) continue;
    rows.push(readRow(index, values, images, note));
    if (rows.length > MAX_ROWS) throw badRequest('TOO_MANY_ROWS', '一次最多导入 250 个地点');
  }
  return { rows };
}

function readRow(row: number, values: Record<(typeof COLUMNS)[number], string>, images: Map<string, Buffer>, note: string): DraftRow {
  const sort = readSort(values['排序'], row - 1);
  const active = readActive(values['上架']);
  const draft: DraftRow = {
    row,
    city: values['城市'],
    name: values['地点'],
    category: values['类型'],
    area: values['区域'],
    address: values['地址'],
    blurb: values['一句话'],
    note,
    sortOrder: sort.value,
    active: active.value,
    imageName: imageBaseName(values['图片']),
    status: 'error',
    message: '',
  };
  const problem = fieldProblem(draft) || sort.problem || active.problem;
  if (problem) {
    draft.message = problem;
    return draft;
  }
  const image = readImage(draft.imageName, draft.sortOrder, images);
  if (image.problem || !image.stored) {
    draft.message = image.problem || '找不到图片';
    return draft;
  }
  draft.image = image.stored;
  draft.status = 'create';
  draft.message = image.stored.warning ? `将新增。${image.stored.warning}` : '将新增';
  return draft;
}

function fieldProblem(row: Pick<DraftRow, 'city' | 'name' | 'category' | 'area' | 'address' | 'blurb' | 'note' | 'imageName'>) {
  if (!row.city) return '请填写城市';
  if (row.city.length > 40) return '城市不能超过 40 个字';
  if (!row.name) return '请填写地点';
  if (row.name.length > 80) return '地点不能超过 80 个字';
  if (!row.category) return '请填写类型';
  if (row.category.length > 40) return '类型不能超过 40 个字';
  if (!row.area) return '请填写区域';
  if (row.area.length > 80) return '区域不能超过 80 个字';
  if (row.address.length > 160) return '地址不能超过 160 个字';
  if (!row.blurb) return '请填写一句话';
  if (row.blurb.length > 160) return '一句话不能超过 160 个字';
  if (row.note.length > MAX_NOTE_LENGTH) return '备注不能超过 1000 个字';
  if (!row.imageName) return '请填写图片文件名';
  return '';
}

function readSort(value: string, fallback: number) {
  if (!value) return { value: fallback, problem: '' };
  if (!/^\d+$/.test(value)) return { value: fallback, problem: '排序需要是 0 到 10000 的整数' };
  const parsed = Number(value);
  if (parsed > 10000) return { value: fallback, problem: '排序需要是 0 到 10000 的整数' };
  return { value: parsed, problem: '' };
}

function readActive(value: string) {
  if (!value || value === '否') return { value: false, problem: '' };
  if (value === '是') return { value: true, problem: '' };
  return { value: false, problem: '上架请填「是」或「否」，空着则先下架' };
}

function readImage(name: string, sortOrder: number, images: Map<string, Buffer>) {
  const named = splitIndexedFile(name);
  if (named.index != null && named.index !== sortOrder) {
    return { problem: '图片序号和排序不一致' };
  }
  const located = locateImage(images, name, sortOrder);
  if (located.mismatch) return { problem: '图片序号和排序不一致' };
  const found = located.body;
  const fileName = located.fileName;
  if (!found || !fileName) return { problem: '找不到图片' };
  const mime = mimeFor(fileName, found);
  if (!mime) return { problem: '图片格式不对，请使用 JPG、PNG 或 WebP' };
  if (found.length > MAX_IMAGE_BYTES) return { problem: '图片不能超过 5MB' };
  const size = imageSize(found, mime);
  const warning = size && Math.abs(size.width / size.height - ASPECT) > 0.04
    ? '图片不是 16:9，建议换成横图'
    : '';
  return { stored: { body: found, mime, warning } satisfies StoredImage, problem: '' };
}

function locateImage(images: Map<string, Buffer>, name: string, sortOrder: number) {
  const exact = findImage(images, name);
  if (exact) return { body: exact.body, fileName: exact.name, mismatch: false };
  const bare = splitIndexedFile(name).index == null ? name : splitIndexedFile(name).bare;
  const candidates = [`${String(sortOrder).padStart(2, '0')}_${bare}`, `${sortOrder}_${bare}`];
  for (const candidate of candidates) {
    const found = findImage(images, candidate);
    if (found) return { body: found.body, fileName: found.name, mismatch: false };
  }
  for (const [key, body] of images) {
    const file = splitIndexedFile(key);
    if (file.bare.toLowerCase() !== bare.toLowerCase()) continue;
    if (file.index === sortOrder) return { body, fileName: key, mismatch: false };
    if (file.index != null) return { body: undefined, fileName: '', mismatch: true };
  }
  return { body: undefined, fileName: '', mismatch: false };
}

function splitIndexedFile(fileName: string) {
  const base = fileName.split('/').pop() ?? fileName;
  const dot = base.lastIndexOf('.');
  const stem = dot > 0 ? base.slice(0, dot) : base;
  const extension = dot > 0 ? base.slice(dot) : '';
  const match = /^(\d+)_(.+)$/.exec(stem);
  if (!match?.[2]) return { index: null as number | null, bare: base };
  return { index: Number(match[1]), bare: `${match[2]}${extension}` };
}

function findImage(images: Map<string, Buffer>, name: string) {
  const lower = name.toLowerCase();
  for (const [key, body] of images) {
    if (key.toLowerCase() === lower) return { name: key, body };
  }
  return undefined;
}

function mimeFor(name: string, body: Buffer) {
  const extension = name.split('.').pop()?.toLowerCase() ?? '';
  const sniffed = sniffImage(body);
  if (sniffed === 'image/jpeg' && (extension === 'jpg' || extension === 'jpeg')) return sniffed;
  if (sniffed === 'image/png' && extension === 'png') return sniffed;
  if (sniffed === 'image/webp' && extension === 'webp') return sniffed;
  return '';
}

function sniffImage(body: Buffer) {
  if (body.length >= 3 && body[0] === 0xff && body[1] === 0xd8 && body[2] === 0xff) return 'image/jpeg';
  if (body.length >= 8 && body[0] === 0x89 && body[1] === 0x50 && body[2] === 0x4e && body[3] === 0x47) return 'image/png';
  if (body.length >= 12 && body.toString('ascii', 0, 4) === 'RIFF' && body.toString('ascii', 8, 12) === 'WEBP') {
    return 'image/webp';
  }
  return '';
}

function imageSize(body: Buffer, mime: string) {
  if (mime === 'image/png' && body.length >= 24) {
    return { width: body.readUInt32BE(16), height: body.readUInt32BE(20) };
  }
  if (mime === 'image/jpeg') return jpegSize(body);
  if (mime === 'image/webp') return webpSize(body);
  return null;
}

function jpegSize(body: Buffer) {
  let offset = 2;
  while (offset + 9 < body.length) {
    if (body[offset] !== 0xff) return null;
    const marker = body[offset + 1] ?? 0;
    if (marker === 0xd8 || marker === 0xd9) {
      offset += 2;
      continue;
    }
    const length = body.readUInt16BE(offset + 2);
    if (length < 2) return null;
    const startOfFrame = (
      marker === 0xc0 || marker === 0xc1 || marker === 0xc2 || marker === 0xc3
      || marker === 0xc5 || marker === 0xc6 || marker === 0xc7 || marker === 0xc9
      || marker === 0xca || marker === 0xcb || marker === 0xcd || marker === 0xce
      || marker === 0xcf
    );
    if (startOfFrame) {
      return { height: body.readUInt16BE(offset + 5), width: body.readUInt16BE(offset + 7) };
    }
    offset += 2 + length;
  }
  return null;
}

function webpSize(body: Buffer) {
  const format = body.toString('ascii', 12, 16);
  if (format === 'VP8X' && body.length >= 30) {
    return { width: 1 + body.readUIntLE(24, 3), height: 1 + body.readUIntLE(27, 3) };
  }
  if (format === 'VP8L' && body.length >= 25 && body[20] === 0x2f) {
    const bits = body.readUInt32LE(21);
    return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1 };
  }
  return null;
}

function classifyRows(rows: DraftRow[], existing: Set<string>) {
  const seen = new Set<string>();
  return rows.map((row) => {
    const { image: _image, ...published } = row;
    if (row.status === 'error') return published;
    const key = placeKey(row.city, row.name);
    if (existing.has(key)) {
      return {
        ...published,
        status: 'skip' as const,
        message: published.note ? '同一城市已有同名地点，将更新备注' : '同一城市已有同名地点，已跳过',
      };
    }
    if (seen.has(key)) {
      return {
        ...published,
        status: 'skip' as const,
        message: published.note ? '表格里同一城市已有同名地点，将更新备注' : '表格里同一城市已有同名地点，已跳过',
      };
    }
    seen.add(key);
    return published;
  });
}

async function loadExistingKeys(db: Database, rows: DraftRow[]) {
  const cities = [...new Set(rows.filter((row) => row.status !== 'error').map((row) => row.city))];
  const keys = new Set<string>();
  if (!cities.length) return keys;
  const found = await db.query<{ city: string; name: string }>(
    `select city, name from outing_places where city = any($1::text[])`,
    [cities],
  );
  for (const row of found.rows) keys.add(placeKey(row.city, row.name));
  return keys;
}

async function ensureCategory(db: Database, name: string) {
  await db.query(
    `insert into outing_place_categories(name, sort_order, active)
     select $1, coalesce(max(sort_order), 0) + 1, true from outing_place_categories
     on conflict (name) do nothing`,
    [name],
  );
}

function report(rows: PlaceImportRow[]): PlaceImportReport {
  return {
    rows,
    summary: {
      create: rows.filter((row) => row.status === 'create').length,
      skip: rows.filter((row) => row.status === 'skip').length,
      error: rows.filter((row) => row.status === 'error').length,
      created: rows.filter((row) => row.status === 'created').length,
      imageFailed: rows.filter((row) => row.status === 'image_failed').length,
    },
  };
}

function placeKey(city: string, name: string) {
  return `${city}\u0000${name}`;
}

function imageBaseName(value: string) {
  const base = value.replaceAll('\\', '/').split('/').pop()?.trim() ?? '';
  if (!base || base === '.' || base === '..') return '';
  return base;
}

function cellText(cell: ExcelJS.Cell) {
  const value = cell.value;
  if (value == null) return '';
  if (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') {
    return String(value).trim();
  }
  if (value instanceof Date) return '';
  if (typeof value === 'object') {
    if ('richText' in value && Array.isArray(value.richText)) {
      return value.richText.map((part) => part.text ?? '').join('').trim();
    }
    if ('result' in value && value.result != null && typeof value.result !== 'object') {
      return String(value.result).trim();
    }
    if ('text' in value && typeof value.text === 'string') return value.text.trim();
  }
  return cell.text?.trim() ?? '';
}

function zipPath(name: string) {
  return name.replaceAll('\\', '/').replace(/^\.?\//, '');
}

function unsafeZipPath(name: string) {
  return zipPath(name).split('/').some((part) => part === '..');
}
