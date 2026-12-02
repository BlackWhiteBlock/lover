/** 只读压缩包里「地点.xlsx」第一行数据的城市，用来在导入列表里区分同名文件。 */

const SIG_CENTRAL = 0x02014b50;
const SIG_END = 0x06054b50;

interface ZipEntry {
  compressed: Uint8Array;
  method: number;
  name: string;
}

export async function readZipCity(file: Blob): Promise<string> {
  const outer = new Uint8Array(await file.arrayBuffer());
  const workbookName = findWorkbookName(outer);
  if (!workbookName) throw new Error('压缩包里没有地点.xlsx');
  const workbook = await readZipEntry(outer, workbookName);
  const city = await cityFromWorkbook(workbook);
  if (!city) throw new Error('表格里没有城市');
  return city;
}

function findWorkbookName(zip: Uint8Array) {
  const names = listEntries(zip).map((entry) => entry.name.replaceAll('\\', '/'));
  return names.find((name) => name === '地点.xlsx' && !name.includes('__MACOSX'))
    ?? names.find((name) => name.endsWith('/地点.xlsx') && !name.includes('__MACOSX'));
}

async function cityFromWorkbook(workbook: Uint8Array) {
  const entries = listEntries(workbook);
  const byName = new Map(entries.map((entry) => [entry.name.replaceAll('\\', '/'), entry]));
  const sheetPath = await sheetPathForCity(byName);
  const sheet = byName.get(sheetPath);
  if (!sheet) return '';
  const strings = await sharedStrings(byName.get('xl/sharedStrings.xml'));
  const xml = await textOf(sheet);
  return firstCity(xml, strings);
}

async function sheetPathForCity(entries: Map<string, ZipEntry>) {
  const workbook = entries.get('xl/workbook.xml');
  const rels = entries.get('xl/_rels/workbook.xml.rels');
  if (!workbook || !rels) return 'xl/worksheets/sheet1.xml';
  const workbookXml = await textOf(workbook);
  const relXml = await textOf(rels);
  const sheets = [...workbookXml.matchAll(/<sheet\b([^>]*)\/?>/g)].map((match) => ({
    id: attribute(match[1] ?? '', 'r:id'),
    name: decodeXml(attribute(match[1] ?? '', 'name')),
  }));
  const chosen = sheets.find((sheet) => sheet.name === '地点') ?? sheets[0];
  if (!chosen?.id) return 'xl/worksheets/sheet1.xml';
  const target = relationshipTarget(relXml, chosen.id);
  if (!target) return 'xl/worksheets/sheet1.xml';
  const normalized = target.replaceAll('\\', '/').replace(/^\//, '');
  return normalized.startsWith('xl/') ? normalized : `xl/${normalized}`;
}

function relationshipTarget(xml: string, id: string) {
  for (const match of xml.matchAll(/<Relationship\b([^>]*)\/?>/g)) {
    const attrs = match[1] ?? '';
    if (attribute(attrs, 'Id') !== id) continue;
    return decodeXml(attribute(attrs, 'Target'));
  }
  return '';
}

async function sharedStrings(entry: ZipEntry | undefined) {
  if (!entry) return [];
  const xml = await textOf(entry);
  return [...xml.matchAll(/<si\b[^>]*>([\s\S]*?)<\/si>/g)].map((match) => {
    const texts = [...(match[1] ?? '').matchAll(/<t\b[^>]*>([\s\S]*?)<\/t>/g)];
    return texts.map((text) => decodeXml(text[1] ?? '')).join('');
  });
}

function firstCity(sheetXml: string, strings: string[]) {
  const header = new Map<number, string>();
  const values = new Map<string, string>();
  for (const match of sheetXml.matchAll(/<c\b([^>]*)>([\s\S]*?)<\/c>/g)) {
    const attrs = match[1] ?? '';
    const ref = attribute(attrs, 'r');
    if (!ref) continue;
    const column = columnIndex(ref);
    const row = rowIndex(ref);
    const value = cellValue(match[2] ?? '', attribute(attrs, 't'), strings);
    if (row === 1) header.set(column, value.trim());
    else values.set(`${row}:${column}`, value.trim());
  }
  const cityColumn = [...header.entries()].find(([, name]) => name === '城市')?.[0];
  if (cityColumn == null) return '';
  const rows = [...values.keys()]
    .map((key) => Number(key.split(':')[0]))
    .filter((row) => row > 1);
  rows.sort((left, right) => left - right);
  for (const row of [...new Set(rows)]) {
    const city = values.get(`${row}:${cityColumn}`) ?? '';
    if (city) return city;
  }
  return '';
}

function cellValue(inner: string, type: string, strings: string[]) {
  if (type === 'inlineStr') {
    const texts = [...inner.matchAll(/<t\b[^>]*>([\s\S]*?)<\/t>/g)];
    return texts.map((text) => decodeXml(text[1] ?? '')).join('');
  }
  const raw = /<v>([\s\S]*?)<\/v>/.exec(inner)?.[1] ?? '';
  const text = decodeXml(raw);
  if (type === 's') return strings[Number(text)] ?? '';
  return text;
}

function attribute(source: string, name: string) {
  return new RegExp(`${name}="([^"]*)"`).exec(source)?.[1] ?? '';
}

function columnIndex(ref: string) {
  const letters = ref.replace(/\d/g, '');
  let index = 0;
  for (const char of letters) index = index * 26 + (char.charCodeAt(0) - 64);
  return index;
}

function rowIndex(ref: string) {
  return Number(ref.replace(/\D/g, '')) || 0;
}

function decodeXml(value: string) {
  return value
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replace(/&#(\d+);/g, (_, code: string) => String.fromCodePoint(Number(code)))
    .replace(/&#x([0-9a-fA-F]+);/g, (_, code: string) => String.fromCodePoint(Number.parseInt(code, 16)));
}

function listEntries(zip: Uint8Array) {
  const utf8 = readCentralDirectory(zip, 'utf-8');
  if (utf8.some((entry) => entry.name.replaceAll('\\', '/').includes('地点.xlsx'))) return utf8;
  return readCentralDirectory(zip, 'gbk');
}

function readCentralDirectory(zip: Uint8Array, encoding: 'gbk' | 'utf-8') {
  const end = findEndOfCentralDirectory(zip);
  const count = readU16(zip, end + 10);
  let cursor = readU32(zip, end + 16);
  const entries: ZipEntry[] = [];
  for (let index = 0; index < count; index += 1) {
    if (readU32(zip, cursor) !== SIG_CENTRAL) break;
    const flags = readU16(zip, cursor + 8);
    const method = readU16(zip, cursor + 10);
    const compressedSize = readU32(zip, cursor + 20);
    const nameLength = readU16(zip, cursor + 28);
    const extraLength = readU16(zip, cursor + 30);
    const commentLength = readU16(zip, cursor + 32);
    const localOffset = readU32(zip, cursor + 42);
    const nameBytes = zip.subarray(cursor + 46, cursor + 46 + nameLength);
    const name = decodeName(nameBytes, flags, encoding);
    const localNameLength = readU16(zip, localOffset + 26);
    const localExtraLength = readU16(zip, localOffset + 28);
    const dataStart = localOffset + 30 + localNameLength + localExtraLength;
    entries.push({
      name,
      method,
      compressed: zip.subarray(dataStart, dataStart + compressedSize),
    });
    cursor += 46 + nameLength + extraLength + commentLength;
  }
  return entries;
}

function decodeName(bytes: Uint8Array, flags: number, encoding: 'gbk' | 'utf-8') {
  if (encoding === 'gbk' && (flags & 0x800) === 0) return new TextDecoder('gbk').decode(bytes);
  return new TextDecoder('utf-8').decode(bytes);
}

async function readZipEntry(zip: Uint8Array, name: string) {
  const entry = listEntries(zip).find((item) => item.name.replaceAll('\\', '/') === name);
  if (!entry) throw new Error('压缩包里没有地点.xlsx');
  return inflate(entry);
}

async function textOf(entry: ZipEntry) {
  return new TextDecoder('utf-8').decode(await inflate(entry));
}

async function inflate(entry: ZipEntry) {
  if (entry.method === 0) return entry.compressed;
  if (entry.method !== 8) throw new Error('压缩包无法打开');
  const copy = new ArrayBuffer(entry.compressed.byteLength);
  new Uint8Array(copy).set(entry.compressed);
  const stream = new Blob([copy]).stream().pipeThrough(new DecompressionStream('deflate-raw'));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

function findEndOfCentralDirectory(zip: Uint8Array) {
  const start = Math.max(0, zip.length - 22 - 0xffff);
  for (let index = zip.length - 22; index >= start; index -= 1) {
    if (readU32(zip, index) === SIG_END) return index;
  }
  throw new Error('压缩包无法打开');
}

function readU16(bytes: Uint8Array, offset: number) {
  return bytes[offset]! | (bytes[offset + 1]! << 8);
}

function readU32(bytes: Uint8Array, offset: number) {
  return readU16(bytes, offset) + readU16(bytes, offset + 2) * 0x10000;
}
