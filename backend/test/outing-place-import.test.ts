import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import test from 'node:test';
import ExcelJS from 'exceljs';
import JSZip from 'jszip';
import { AppError } from '../src/errors.js';
import {
  buildPlaceImportTemplate,
  confirmPlaceImport,
  previewPlaceImport,
  type PlaceImportReport,
} from '../src/outing-place-import.js';

const png = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);

function widePng() {
  const body = Buffer.from(png);
  body.writeUInt32BE(16, 16);
  body.writeUInt32BE(9, 20);
  return body;
}

async function workbookBuffer(rows: string[][], columns?: string[]) {
  const workbook = new ExcelJS.Workbook();
  const sheet = workbook.addWorksheet('地点');
  sheet.addRow(columns ?? ['城市', '地点', '类型', '区域', '地址', '一句话', '排序', '上架', '图片']);
  for (const row of rows) sheet.addRow(row);
  return Buffer.from(await workbook.xlsx.writeBuffer());
}

async function zipOf(xlsx: Buffer, images: Record<string, Buffer> = {}, folder = '') {
  const zip = new JSZip();
  zip.file(`${folder}地点.xlsx`, xlsx);
  for (const [name, body] of Object.entries(images)) zip.file(`${folder}images/${name}`, body);
  return zip.generateAsync({ type: 'nodebuffer' });
}

function memoryDb(existing: { city: string; name: string }[] = []) {
  const places = existing.map((item) => ({
    ...item,
    id: randomUUID(),
    imageKey: '',
    note: '',
    latitude: null as number | null,
    longitude: null as number | null,
  }));
  let stored = 0;
  const db = {
    places,
    stored,
    async query(sql: string, values: unknown[] = []) {
      const text = sql.trim();
      if (text.startsWith('select city, name from outing_places')) {
        const cities = values[0] as string[];
        const rows = places.filter((item) => cities.includes(item.city));
        return { rows, rowCount: rows.length };
      }
      if (text.startsWith('insert into outing_cities')) return { rows: [{ id: 'city-1' }], rowCount: 1 };
      if (text.startsWith('insert into outing_city_areas')) return { rows: [], rowCount: 1 };
      if (text.startsWith('insert into outing_place_categories')) return { rows: [], rowCount: 1 };
      if (text.startsWith('insert into outing_places')) {
        const id = randomUUID();
        places.push({
          id,
          city: String(values[0]),
          name: String(values[1]),
          imageKey: '',
          note: String(values[3] ?? ''),
          latitude: null,
          longitude: null,
        });
        return { rows: [{ id }], rowCount: 1 };
      }
      if (text.startsWith('update outing_places set note')) {
        const place = places.find((item) => item.city === values[0] && item.name === values[1]);
        if (place) place.note = String(values[2]);
        return { rows: [], rowCount: place ? 1 : 0 };
      }
      if (text.startsWith('update outing_places set latitude')) {
        const place = places.find((item) => item.id === values[0]);
        if (place) {
          place.latitude = Number(values[1]);
          place.longitude = Number(values[2]);
        }
        return { rows: [], rowCount: place ? 1 : 0 };
      }
      if (text.startsWith('update outing_places set image_key')) {
        const place = places.find((item) => item.id === values[0]);
        if (place) place.imageKey = String(values[1]);
        return { rows: [], rowCount: place ? 1 : 0 };
      }
      throw new Error(`unexpected sql: ${text}`);
    },
  };
  return {
    db,
    places,
    storeImage: async () => {
      stored += 1;
      db.stored = stored;
    },
    failImage: async () => {
      throw new Error('upload failed');
    },
  };
}

function rowOf(report: PlaceImportReport, name: string) {
  const row = report.rows.find((item) => item.name === name);
  assert.ok(row);
  return row;
}

test('template contains the place columns and one example', async () => {
  const workbook = new ExcelJS.Workbook();
  await workbook.xlsx.load(await buildPlaceImportTemplate() as unknown as ExcelJS.Buffer);
  const sheet = workbook.getWorksheet('地点');
  assert.ok(sheet);
  assert.deepEqual(
    [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map((column) => sheet.getRow(1).getCell(column).text),
    ['城市', '地点', '类型', '区域', '地址', '一句话', '排序', '上架', '图片', '备注'],
  );
  assert.equal(sheet.getRow(2).getCell(2).text, '玄武湖');
  assert.equal(sheet.getRow(2).getCell(8).text, '');
  assert.equal(sheet.getRow(2).getCell(9).text, '01_玄武湖.jpg');
  assert.equal(sheet.getRow(2).getCell(10).text, '景区周一闭馆，入园需要预约');
});

test('a note is stored on a new place and written onto an existing place', async () => {
  const columns = ['城市', '地点', '类型', '区域', '地址', '一句话', '排序', '上架', '图片', '备注'];
  const xlsx = await workbookBuffer([
    ['南京', '中山陵', '经典必游', '玄武区', '石象路7号', '台阶很长', '1', '是', '01_中山陵.png', '周一闭馆'],
    ['南京', '玄武湖', '经典必游', '玄武区', '', '沿湖走走', '', '', 'xuanwu.png', '周末人很多'],
  ], columns);
  const zip = await zipOf(xlsx, { '01_中山陵.png': widePng(), 'xuanwu.png': png });
  const memory = memoryDb([{ city: '南京', name: '玄武湖' }]);
  const report = await confirmPlaceImport(memory.db as never, zip, async () => {});
  assert.equal(memory.places.find((item) => item.name === '中山陵')?.note, '周一闭馆');
  assert.equal(memory.places.find((item) => item.name === '玄武湖')?.note, '周末人很多');
  assert.equal(rowOf(report, '玄武湖').status, 'skip');
  assert.match(rowOf(report, '玄武湖').message, /备注已更新/);
});

test('an image named with the sort prefix matches that row', async () => {
  const xlsx = await workbookBuffer([
    ['南京', '中山陵', '经典必游', '玄武区', '石象路7号', '台阶很长', '1', '是', '中山陵.png'],
    ['南京', '美龄宫', '经典必游', '玄武区', '', '林荫很安静', '2', '', '02_美龄宫.png'],
    ['南京', '灵谷寺', '经典必游', '玄武区', '', '松林很静', '3', '', '01_灵谷寺.png'],
  ]);
  const zip = await zipOf(xlsx, {
    '01_中山陵.png': widePng(),
    '02_美龄宫.png': png,
    '01_灵谷寺.png': png,
  });
  const { db } = memoryDb();
  const report = await previewPlaceImport(db as never, zip);
  assert.equal(rowOf(report, '中山陵').status, 'create');
  assert.equal(rowOf(report, '美龄宫').status, 'create');
  assert.equal(rowOf(report, '灵谷寺').message, '图片序号和排序不一致');
});

test('preview marks new rows, duplicates, missing images and bad files', async () => {
  const xlsx = await workbookBuffer([
    ['苏州', '拙政园', '园林', '姑苏区', '东北街178号', '园子很大', '3', '是', 'zhuozheng.png'],
    ['苏州', '拙政园', '园林', '姑苏区', '东北街178号', '园子很大', '', '', 'zhuozheng.png'],
    ['苏州', '', '园林', '姑苏区', '', '园子很大', '', '', 'zhuozheng.png'],
    ['苏州', '虎丘', '园林', '姑苏区', '', '山上有塔', '', '也许', 'huqiu.png'],
    ['苏州', '平江路', '街区', '姑苏区', '', '沿河走走', '', '', 'missing.png'],
    ['南京', '玄武湖', '经典必游', '玄武区', '', '沿湖走走', '', '', 'square.png'],
    ['杭州', '西湖', '湖', '西湖区', '', '湖面很大', '', '否', 'huge.jpg'],
    ['杭州', '灵隐寺', '寺庙', '西湖区', '', '山里安静', '', '', 'text.jpg'],
  ]);
  const huge = Buffer.alloc(5 * 1024 * 1024 + 1);
  huge[0] = 0xff;
  huge[1] = 0xd8;
  huge[2] = 0xff;
  const zip = await zipOf(xlsx, {
    'zhuozheng.png': widePng(),
    'square.png': png,
    'huge.jpg': huge,
    'text.jpg': Buffer.from('not an image'),
  }, 'pack/');
  const { db } = memoryDb([{ city: '南京', name: '玄武湖' }]);
  const report = await previewPlaceImport(db as never, zip);
  assert.equal(rowOf(report, '拙政园').status, 'create');
  assert.equal(rowOf(report, '拙政园').active, true);
  assert.equal(rowOf(report, '拙政园').sortOrder, 3);
  assert.equal(report.rows.filter((item) => item.name === '拙政园')[1]?.status, 'skip');
  assert.match(report.rows.filter((item) => item.name === '拙政园')[1]?.message ?? '', /表格里/);
  assert.equal(report.rows.find((item) => item.row === 4)?.message, '请填写地点');
  assert.match(rowOf(report, '虎丘').message, /上架请填/);
  assert.equal(rowOf(report, '平江路').message, '找不到图片');
  assert.equal(rowOf(report, '玄武湖').status, 'skip');
  assert.match(rowOf(report, '玄武湖').message, /已有同名地点/);
  assert.match(rowOf(report, '西湖').message, /5MB/);
  assert.equal(rowOf(report, '西湖').active, false);
  assert.match(rowOf(report, '灵隐寺').message, /格式不对/);
  assert.equal(report.summary.create, 1);
});

test('a square picture is imported with a 16:9 warning', async () => {
  const xlsx = await workbookBuffer([
    ['苏州', '网师园', '园林', '姑苏区', '', '园子精致', '', '', 'wangshi.png'],
  ]);
  const zip = await zipOf(xlsx, { 'wangshi.png': png });
  const { db } = memoryDb();
  const report = await previewPlaceImport(db as never, zip);
  assert.equal(report.rows[0]?.status, 'create');
  assert.match(report.rows[0]?.message ?? '', /16:9/);
});

test('confirm writes new places, skips existing names, and keeps the place when the picture fails', async () => {
  const xlsx = await workbookBuffer([
    ['苏州', '留园', '园林', '姑苏区', '留园路338号', '廊子很长', '8', '是', 'liuyuan.png'],
    ['苏州', '沧浪亭', '园林', '姑苏区', '', '门外有河', '', '', 'canglang.png'],
    ['南京', '玄武湖', '经典必游', '玄武区', '', '沿湖走走', '', '', 'xuanwu.png'],
  ]);
  const zip = await zipOf(xlsx, {
    'liuyuan.png': widePng(),
    'canglang.png': png,
    'xuanwu.png': png,
  });
  const memory = memoryDb([{ city: '南京', name: '玄武湖' }]);
  let uploads = 0;
  const report = await confirmPlaceImport(memory.db as never, zip, async () => {
    uploads += 1;
    if (uploads === 2) throw new Error('upload failed');
  });
  assert.equal(rowOf(report, '留园').status, 'created');
  assert.equal(rowOf(report, '留园').active, true);
  assert.equal(rowOf(report, '沧浪亭').status, 'image_failed');
  assert.equal(rowOf(report, '沧浪亭').message, '地点已导入，图片失败');
  assert.equal(rowOf(report, '玄武湖').status, 'skip');
  assert.equal(memory.places.filter((item) => item.city === '苏州').length, 2);
  assert.equal(memory.places.filter((item) => item.name === '沧浪亭' && item.imageKey).length, 0);
  assert.equal(report.summary.created, 1);
  assert.equal(report.summary.imageFailed, 1);
  assert.equal(report.summary.skip, 1);
});

test('confirm stores a coordinate when the address can be located', async () => {
  const xlsx = await workbookBuffer([
    ['南京', '美龄宫', '经典必游', '玄武区', '中山陵园内', '林荫很安静', '3', '是', 'meiling.png'],
    ['南京', '没有门牌', '经典必游', '玄武区', '某条路', '只是试试', '', '', 'none.png'],
  ]);
  const zip = await zipOf(xlsx, { 'meiling.png': png, 'none.png': png });
  const memory = memoryDb();
  const report = await confirmPlaceImport(memory.db as never, zip, async () => {}, async (_city, _area, address) => {
    if (address === '中山陵园内') return { latitude: 32.042, longitude: 118.848 };
    return null;
  });
  const located = memory.places.find((item) => item.name === '美龄宫');
  assert.equal(located?.latitude, 32.042);
  assert.equal(located?.longitude, 118.848);
  assert.match(rowOf(report, '没有门牌').message, /地址未查到坐标/);
});

test('a zip without the workbook is rejected', async () => {
  const zip = new JSZip();
  zip.file('images/a.png', png);
  const body = await zip.generateAsync({ type: 'nodebuffer' });
  await assert.rejects(
    () => previewPlaceImport(memoryDb().db as never, body),
    (error: unknown) => error instanceof AppError && /地点\.xlsx/.test(error.message),
  );
});

test('more than 250 places is rejected', async () => {
  const rows = Array.from({ length: 251 }, (_, index) => [
    '苏州', `地点${index}`, '园林', '姑苏区', '', '一句话', '', '', 'a.png',
  ]);
  const zip = await zipOf(await workbookBuffer(rows), { 'a.png': png });
  await assert.rejects(
    () => previewPlaceImport(memoryDb().db as never, zip),
    (error: unknown) => error instanceof AppError && /250/.test(error.message),
  );
});
