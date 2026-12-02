// Test helper: builds small ZIP archives, including deliberately broken ones.
// Not part of the deployed function.

const encoder = new TextEncoder();

const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

export function crc32(bytes: Uint8Array): number {
  let c = 0xffffffff;
  for (const b of bytes) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

export async function deflateRaw(bytes: Uint8Array): Promise<Uint8Array> {
  const stream = new Blob([bytes as BlobPart]).stream().pipeThrough(new CompressionStream('deflate-raw'));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

export interface ZipPart {
  name: string;
  data: Uint8Array | string;
  /** Pre-compressed bytes; `data` is then only used for size and CRC. */
  packed?: Uint8Array;
  flags?: number;
  method?: number;
  /** Overrides for writing lies into the directory. */
  declaredSize?: number;
  declaredCrc?: number;
  localName?: string;
}

function le(value: number, bytes: number): number[] {
  const out: number[] = [];
  for (let i = 0; i < bytes; i++) out.push((value >>> (8 * i)) & 0xff);
  return out;
}

export function buildZip(parts: ZipPart[], options: { trailing?: Uint8Array; entryCount?: number } = {}): Uint8Array {
  const chunks: number[] = [];
  const directory: number[] = [];
  for (const part of parts) {
    const raw = typeof part.data === 'string' ? encoder.encode(part.data) : part.data;
    const body = part.packed ?? raw;
    const method = part.method ?? (part.packed ? 8 : 0);
    const name = encoder.encode(part.name);
    const localName = encoder.encode(part.localName ?? part.name);
    const crc = part.declaredCrc ?? crc32(raw);
    const size = part.declaredSize ?? raw.length;
    const flags = part.flags ?? 0;
    const offset = chunks.length;
    chunks.push(
      ...le(0x04034b50, 4), ...le(20, 2), ...le(flags, 2), ...le(method, 2), ...le(0, 4),
      ...le(crc, 4), ...le(body.length, 4), ...le(size, 4), ...le(localName.length, 2), ...le(0, 2),
      ...localName, ...body,
    );
    directory.push(
      ...le(0x02014b50, 4), ...le(20, 2), ...le(20, 2), ...le(flags, 2), ...le(method, 2), ...le(0, 4),
      ...le(crc, 4), ...le(body.length, 4), ...le(size, 4), ...le(name.length, 2), ...le(0, 2), ...le(0, 2),
      ...le(0, 2), ...le(0, 2), ...le(0, 4), ...le(offset, 4), ...name,
    );
  }
  const directoryOffset = chunks.length;
  const count = options.entryCount ?? parts.length;
  chunks.push(
    ...directory,
    ...le(0x06054b50, 4), ...le(0, 2), ...le(0, 2), ...le(count, 2), ...le(count, 2),
    ...le(directory.length, 4), ...le(directoryOffset, 4), ...le(0, 2),
    ...(options.trailing ?? []),
  );
  return new Uint8Array(chunks);
}

const MAIN = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const REL = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

export const CONTENT_TYPES = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>`;

export function workbookXml(sheetName = 'Budget'): string {
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="${MAIN}" xmlns:r="${REL}"><sheets><sheet name="${sheetName}" sheetId="1" r:id="rId1"/></sheets></workbook>`;
}

export const WORKBOOK_RELS = `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="${REL}/worksheet" Target="worksheets/sheet1.xml"/></Relationships>`;

export const AMOUNTS = [20, 30, 40, 50, 60, 70, 80, 90];

/** `total` is the raw XML of cell C10, or a formula when it starts with "=". */
export function sheetXml(total = '=SUM(C2:C9)', amounts: (number | string)[] = AMOUNTS): string {
  const rows = amounts.map((amount, i) => `<row r="${i + 2}"><c r="C${i + 2}"><v>${amount}</v></c></row>`).join('');
  const c10 = total.startsWith('=')
    ? `<c r="C10"><f>${total.slice(1)}</f><v>0</v></c>`
    : total;
  return `<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<worksheet xmlns="${MAIN}"><sheetData><row r="1"><c r="C1" t="inlineStr"><is><t>Amount</t></is></c></row>${rows}<row r="10">${c10}</row></sheetData></worksheet>`;
}

export interface WorkbookOptions {
  contentTypes?: string;
  workbook?: string;
  rels?: string;
  sheet?: string;
  extra?: ZipPart[];
}

export function workbookParts(options: WorkbookOptions = {}): ZipPart[] {
  return [
    { name: '[Content_Types].xml', data: options.contentTypes ?? CONTENT_TYPES },
    { name: 'xl/workbook.xml', data: options.workbook ?? workbookXml() },
    { name: 'xl/_rels/workbook.xml.rels', data: options.rels ?? WORKBOOK_RELS },
    { name: 'xl/worksheets/sheet1.xml', data: options.sheet ?? sheetXml() },
    ...(options.extra ?? []),
  ];
}

export function minimalWorkbook(options: WorkbookOptions = {}): Uint8Array {
  return buildZip(workbookParts(options));
}

export const EXPECTED: Record<string, number> = Object.fromEntries(
  AMOUNTS.map((amount, i) => [`C${i + 2}`, amount]),
);
