import JSZip from 'jszip';

/** 读写地点导入用的简单表格。不依赖 exceljs，避免它带入有漏洞的 unzipper。 */

export async function writeXlsxTable(rows: string[][], sheetName = '地点') {
  const zip = new JSZip();
  zip.file('[Content_Types].xml', contentTypes());
  zip.file('_rels/.rels', rootRels());
  zip.file('xl/workbook.xml', workbookXml(sheetName));
  zip.file('xl/_rels/workbook.xml.rels', workbookRels());
  zip.file('xl/worksheets/sheet1.xml', sheetXml(rows));
  return zip.generateAsync({ type: 'nodebuffer', compression: 'DEFLATE' });
}

export async function readXlsxTable(buffer: Buffer) {
  const zip = await JSZip.loadAsync(buffer);
  const shared = await sharedStrings(zip);
  const sheet = await zip.file(await firstSheetPath(zip))?.async('string');
  if (!sheet) return [] as string[][];
  return parseSheet(sheet, shared);
}

function contentTypes() {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>`;
}

function rootRels() {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>`;
}

function workbookXml(sheetName: string) {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets><sheet name="${escapeXml(sheetName)}" sheetId="1" r:id="rId1"/></sheets>
</workbook>`;
}

function workbookRels() {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>`;
}

function sheetXml(rows: string[][]) {
  const body = rows.map((row, rowIndex) => {
    const cells = row.map((value, column) => {
      const ref = `${columnName(column)}${rowIndex + 1}`;
      return `<c r="${ref}" t="inlineStr"><is><t xml:space="preserve">${escapeXml(value)}</t></is></c>`;
    }).join('');
    return `<row r="${rowIndex + 1}">${cells}</row>`;
  }).join('');
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <sheetData>${body}</sheetData>
</worksheet>`;
}

function columnName(index: number) {
  let name = '';
  let current = index + 1;
  while (current > 0) {
    const remainder = (current - 1) % 26;
    name = String.fromCharCode(65 + remainder) + name;
    current = Math.floor((current - 1) / 26);
  }
  return name;
}

function escapeXml(value: string) {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

async function sharedStrings(zip: JSZip) {
  const xml = await zip.file('xl/sharedStrings.xml')?.async('string');
  if (!xml) return [] as string[];
  return [...xml.matchAll(/<si\b[^>]*>([\s\S]*?)<\/si>/g)].map((match) => {
    const texts = [...(match[1] ?? '').matchAll(/<t\b[^>]*>([\s\S]*?)<\/t>/g)].map((part) => decodeXml(part[1] ?? ''));
    return texts.join('');
  });
}

async function firstSheetPath(zip: JSZip) {
  const rels = await zip.file('xl/_rels/workbook.xml.rels')?.async('string');
  const workbook = await zip.file('xl/workbook.xml')?.async('string');
  const firstId = workbook?.match(/<sheet\b[^>]*r:id="([^"]+)"/)?.[1];
  const target = firstId && rels
    ? rels.match(new RegExp(`Id="${firstId}"[^>]*Target="([^"]+)"`))?.[1]
      ?? rels.match(new RegExp(`Target="([^"]+)"[^>]*Id="${firstId}"`))?.[1]
    : undefined;
  if (!target) return 'xl/worksheets/sheet1.xml';
  const normalized = target.replace(/^\//, '');
  return normalized.startsWith('xl/') ? normalized : `xl/${normalized}`;
}

function parseSheet(xml: string, shared: string[]) {
  const table: string[][] = [];
  for (const row of xml.matchAll(/<row\b([^>]*)>([\s\S]*?)<\/row>/g)) {
    const rowAttrs = row[1] ?? '';
    const rowBody = row[2] ?? '';
    const rowNumber = Number(attribute(rowAttrs, 'r') ?? table.length + 1);
    const cells: string[] = [];
    for (const cell of rowBody.matchAll(/<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const cellAttrs = cell[1] ?? '';
      const ref = attribute(cellAttrs, 'r') ?? '';
      const column = columnIndex(ref);
      if (column < 0) continue;
      cells[column] = cellText(cellAttrs, cell[2] ?? '', shared);
    }
    while (table.length < rowNumber - 1) table.push([]);
    table[rowNumber - 1] = cells.map((value) => value ?? '');
  }
  return table;
}

function cellText(attrs: string, body: string, shared: string[]) {
  const type = attribute(attrs, 't');
  if (type === 'inlineStr') {
    return [...body.matchAll(/<t\b[^>]*>([\s\S]*?)<\/t>/g)].map((part) => decodeXml(part[1] ?? '')).join('').trim();
  }
  const value = decodeXml(body.match(/<v\b[^>]*>([\s\S]*?)<\/v>/)?.[1] ?? '').trim();
  if (type === 's') return (shared[Number(value)] ?? '').trim();
  return value;
}

function attribute(attrs: string, name: string) {
  return attrs.match(new RegExp(`\\b${name}="([^"]*)"`))?.[1];
}

function columnIndex(ref: string) {
  const letters = ref.match(/^[A-Z]+/i)?.[0];
  if (!letters) return -1;
  let index = 0;
  for (const char of letters.toUpperCase()) index = index * 26 + char.charCodeAt(0) - 64;
  return index - 1;
}

function decodeXml(value: string) {
  return value
    .replace(/&#x([0-9a-fA-F]+);/g, (_, hex: string) => String.fromCodePoint(Number.parseInt(hex, 16)))
    .replace(/&#(\d+);/g, (_, num: string) => String.fromCodePoint(Number(num)))
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
}
