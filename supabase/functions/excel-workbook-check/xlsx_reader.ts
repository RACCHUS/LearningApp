// Reads the few cells the Budget exercise needs out of an uploaded .xlsx.
//
// The bytes are hostile until proven otherwise. This file is therefore kept
// free of capabilities: it imports nothing, and it never touches the network,
// the environment, the file system, timers or dynamic code. It takes bytes and
// returns a plain object. `reader_capability_test.ts` fails the build if that
// stops being true. Nothing in a workbook is executed: formulas are returned
// as text, cached results are ignored, links are never followed.
//
// It is deliberately not a general Excel reader. It opens at most four parts
// of the package (content types, the workbook, its relationships, the Budget
// sheet), each under a hard size limit, and ignores the rest without
// expanding them. A workbook that carries macros, embedded objects or links
// to other workbooks is refused before any part is opened.

export const MAX_WORKBOOK_BYTES = 1024 * 1024;
const MAX_ENTRIES = 200;
const MAX_PART_BYTES = 2 * 1024 * 1024;
const MAX_TOTAL_EXPANDED_BYTES = 4 * 1024 * 1024;
const MAX_SHEETS = 64;
const MAX_CELLS = 50_000;
const MAX_XML_DEPTH = 64;
const MAX_ATTRIBUTES = 64;
export const MAX_FORMULA_CHARS = 256;

export type RejectCode =
  | 'empty'
  | 'too_large'
  | 'not_xlsx'
  | 'archive_damaged'
  | 'archive_unsupported'
  | 'password_protected'
  | 'macros'
  | 'linked_workbook'
  | 'not_a_workbook'
  | 'workbook_damaged'
  | 'workbook_unsupported';

export type CellSnapshot =
  | { kind: 'empty' }
  | { kind: 'number'; value: number }
  | { kind: 'text' }
  | { kind: 'other' }
  /** `form` is 'plain' for an ordinary formula; anything else cannot be checked. */
  | { kind: 'formula'; form: 'plain' | 'shared' | 'array' | 'table'; text: string };

export interface WorkbookSnapshot {
  /** Every worksheet name, in workbook order. */
  sheetNames: string[];
  /** The name as the learner typed it, or null when no sheet is called Budget. */
  budgetSheetName: string | null;
  /** C2..C10 of the Budget sheet. A cell that is absent is `{kind: 'empty'}`. */
  cells: Record<string, CellSnapshot>;
}

export type ReadResult =
  | { ok: true; snapshot: WorkbookSnapshot }
  | { ok: false; code: RejectCode };

export const TRACKED_CELLS: readonly string[] = [
  'C2', 'C3', 'C4', 'C5', 'C6', 'C7', 'C8', 'C9', 'C10',
];

class Rejected extends Error {
  constructor(readonly code: RejectCode) {
    super(code);
  }
}

function reject(code: RejectCode): never {
  throw new Rejected(code);
}

// ---------------------------------------------------------------- ZIP ------

interface ZipEntry {
  name: string;
  method: number;
  crc: number;
  compressedSize: number;
  size: number;
  localOffset: number;
}

function u16(b: Uint8Array, o: number): number {
  return b[o] | (b[o + 1] << 8);
}

function u32(b: Uint8Array, o: number): number {
  return (b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)) >>> 0;
}

const CRC_TABLE: Uint32Array = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(bytes: Uint8Array): number {
  let c = 0xffffffff;
  for (let i = 0; i < bytes.length; i++) c = CRC_TABLE[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

/** Names are compared the way Windows and Excel treat them. */
function canonicalName(name: string): string {
  return name.replace(/\\/g, '/').toLowerCase();
}

function readDirectory(bytes: Uint8Array): { entries: ZipEntry[]; directoryOffset: number } {
  if (bytes.length < 4 || u32(bytes, 0) !== 0x04034b50) {
    // An encrypted workbook is an OLE compound file, not a ZIP archive.
    if (bytes.length >= 8 && u32(bytes, 0) === 0xe011cfd0 && u32(bytes, 4) === 0xe11ab1a1) {
      reject('password_protected');
    }
    reject('not_xlsx');
  }
  // The end-of-directory record is the last thing in the file, apart from an
  // optional comment. Requiring it to end exactly at the last byte rules out
  // files that are two archives at once.
  let end = -1;
  const lowest = Math.max(0, bytes.length - 22 - 0xffff);
  for (let o = bytes.length - 22; o >= lowest; o--) {
    if (u32(bytes, o) === 0x06054b50 && o + 22 + u16(bytes, o + 20) === bytes.length) {
      end = o;
      break;
    }
  }
  if (end < 0) reject('archive_damaged');
  const diskNumber = u16(bytes, end + 4);
  const directoryDisk = u16(bytes, end + 6);
  const entriesHere = u16(bytes, end + 8);
  const entryCount = u16(bytes, end + 10);
  const directorySize = u32(bytes, end + 12);
  const directoryOffset = u32(bytes, end + 16);
  if (diskNumber !== 0 || directoryDisk !== 0 || entriesHere !== entryCount) {
    reject('archive_unsupported');
  }
  // ZIP64 is for archives far larger than anything accepted here.
  if (entryCount === 0xffff || directoryOffset === 0xffffffff || directorySize === 0xffffffff) {
    reject('archive_unsupported');
  }
  if (entryCount === 0 || entryCount > MAX_ENTRIES) reject('archive_unsupported');
  if (directoryOffset + directorySize !== end) reject('archive_damaged');

  const entries: ZipEntry[] = [];
  const seen = new Set<string>();
  let o = directoryOffset;
  for (let i = 0; i < entryCount; i++) {
    if (o + 46 > end || u32(bytes, o) !== 0x02014b50) reject('archive_damaged');
    const flags = u16(bytes, o + 8);
    const method = u16(bytes, o + 10);
    const crc = u32(bytes, o + 16);
    const compressedSize = u32(bytes, o + 20);
    const size = u32(bytes, o + 24);
    const nameLength = u16(bytes, o + 28);
    const extraLength = u16(bytes, o + 30);
    const commentLength = u16(bytes, o + 32);
    const startDisk = u16(bytes, o + 34);
    const localOffset = u32(bytes, o + 42);
    const next = o + 46 + nameLength + extraLength + commentLength;
    if (next > end || nameLength === 0) reject('archive_damaged');
    if (flags & 0x0001) reject('password_protected');
    if (startDisk !== 0) reject('archive_unsupported');
    if (compressedSize === 0xffffffff || size === 0xffffffff || localOffset === 0xffffffff) {
      reject('archive_unsupported');
    }
    let name = '';
    for (let k = 0; k < nameLength; k++) {
      const c = bytes[o + 46 + k];
      // Excel only writes plain ASCII part names. Anything else is not a part
      // this reader opens, but a control character is never legitimate.
      if (c < 0x20 || c === 0x7f) reject('archive_damaged');
      name += String.fromCharCode(c);
    }
    const canonical = canonicalName(name);
    // Two entries with one name let two readers see two different workbooks.
    if (seen.has(canonical)) reject('archive_damaged');
    seen.add(canonical);
    entries.push({ name: canonical, method, crc, compressedSize, size, localOffset });
    o = next;
  }
  if (o !== end) reject('archive_damaged');
  return { entries, directoryOffset };
}

/** Parts that only exist in workbooks carrying code, objects or live links. */
function refuseActiveContent(entries: ZipEntry[]): void {
  for (const { name } of entries) {
    if (
      name.endsWith('vbaproject.bin') || name.endsWith('vbadata.xml') ||
      name.startsWith('xl/macrosheets/') || name.startsWith('xl/dialogsheets/') ||
      name.startsWith('xl/activex/') || name.startsWith('xl/embeddings/') ||
      name.startsWith('xl/webextensions/') || name.startsWith('customui/')
    ) {
      reject('macros');
    }
    if (
      name.startsWith('xl/externallinks/') || name === 'xl/connections.xml' ||
      name.startsWith('xl/querytables/')
    ) {
      reject('linked_workbook');
    }
  }
}

// ------------------------------------------------------------- inflate -----
// A plain DEFLATE decoder (RFC 1951). Output can never exceed `expected`
// bytes: a part that expands past its declared size is refused mid-stream, so
// a compression bomb costs at most the declared, already limited, size.

const LENGTH_BASE = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
const LENGTH_EXTRA = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0];
const DIST_BASE = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577];
const DIST_EXTRA = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13];
const CODE_LENGTH_ORDER = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];

interface Huffman {
  count: Uint16Array;
  symbol: Uint16Array;
}

function buildHuffman(lengths: ArrayLike<number>, n: number): Huffman {
  const count = new Uint16Array(16);
  for (let i = 0; i < n; i++) count[lengths[i]]++;
  // More codes of a length than that length can hold is not a prefix code.
  let left = 1;
  for (let len = 1; len < 16; len++) {
    left = (left << 1) - count[len];
    if (left < 0) reject('archive_damaged');
  }
  const offsets = new Uint16Array(16);
  for (let len = 1; len < 15; len++) offsets[len + 1] = offsets[len] + count[len];
  const symbol = new Uint16Array(n);
  for (let i = 0; i < n; i++) if (lengths[i] !== 0) symbol[offsets[lengths[i]]++] = i;
  return { count, symbol };
}

const FIXED_LITERALS: Huffman = (() => {
  const lengths = new Uint8Array(288);
  for (let i = 0; i < 144; i++) lengths[i] = 8;
  for (let i = 144; i < 256; i++) lengths[i] = 9;
  for (let i = 256; i < 280; i++) lengths[i] = 7;
  for (let i = 280; i < 288; i++) lengths[i] = 8;
  return buildHuffman(lengths, 288);
})();

const FIXED_DISTANCES: Huffman = buildHuffman(new Uint8Array(30).fill(5), 30);

function inflate(src: Uint8Array, expected: number): Uint8Array {
  const out = new Uint8Array(expected);
  let outPos = 0;
  let pos = 0;
  let bitBuffer = 0;
  let bitCount = 0;

  const bits = (need: number): number => {
    let value = bitBuffer;
    while (bitCount < need) {
      if (pos >= src.length) reject('archive_damaged');
      value |= src[pos++] << bitCount;
      bitCount += 8;
    }
    bitBuffer = value >>> need;
    bitCount -= need;
    return value & ((1 << need) - 1);
  };

  const decode = (h: Huffman): number => {
    let code = 0;
    let first = 0;
    let index = 0;
    for (let len = 1; len <= 15; len++) {
      code |= bits(1);
      const count = h.count[len];
      if (code - count < first) return h.symbol[index + (code - first)];
      index += count;
      first += count;
      first <<= 1;
      code <<= 1;
    }
    return reject('archive_damaged');
  };

  let last = 0;
  do {
    last = bits(1);
    const type = bits(2);
    if (type === 0) {
      bitBuffer = 0;
      bitCount = 0;
      if (pos + 4 > src.length) reject('archive_damaged');
      const length = u16(src, pos);
      if ((length ^ u16(src, pos + 2)) !== 0xffff) reject('archive_damaged');
      pos += 4;
      if (pos + length > src.length || outPos + length > expected) reject('archive_damaged');
      out.set(src.subarray(pos, pos + length), outPos);
      pos += length;
      outPos += length;
    } else if (type === 1 || type === 2) {
      let literals = FIXED_LITERALS;
      let distances = FIXED_DISTANCES;
      if (type === 2) {
        const literalCount = bits(5) + 257;
        const distanceCount = bits(5) + 1;
        const codeLengthCount = bits(4) + 4;
        if (literalCount > 286 || distanceCount > 30) reject('archive_damaged');
        const lengths = new Uint8Array(320);
        for (let i = 0; i < codeLengthCount; i++) lengths[CODE_LENGTH_ORDER[i]] = bits(3);
        const codeLengths = buildHuffman(lengths.subarray(0, 19), 19);
        lengths.fill(0);
        let i = 0;
        while (i < literalCount + distanceCount) {
          const symbol = decode(codeLengths);
          if (symbol < 16) {
            lengths[i++] = symbol;
            continue;
          }
          let repeated = 0;
          let times = 0;
          if (symbol === 16) {
            if (i === 0) reject('archive_damaged');
            repeated = lengths[i - 1];
            times = 3 + bits(2);
          } else if (symbol === 17) {
            times = 3 + bits(3);
          } else {
            times = 11 + bits(7);
          }
          if (i + times > literalCount + distanceCount) reject('archive_damaged');
          while (times-- > 0) lengths[i++] = repeated;
        }
        if (lengths[256] === 0) reject('archive_damaged');
        literals = buildHuffman(lengths.subarray(0, literalCount), literalCount);
        distances = buildHuffman(lengths.subarray(literalCount, literalCount + distanceCount), distanceCount);
      }
      for (;;) {
        const symbol = decode(literals);
        if (symbol < 256) {
          if (outPos >= expected) reject('archive_damaged');
          out[outPos++] = symbol;
        } else if (symbol === 256) {
          break;
        } else {
          const lengthIndex = symbol - 257;
          if (lengthIndex >= 29) reject('archive_damaged');
          const length = LENGTH_BASE[lengthIndex] + bits(LENGTH_EXTRA[lengthIndex]);
          const distanceSymbol = decode(distances);
          if (distanceSymbol >= 30) reject('archive_damaged');
          const distance = DIST_BASE[distanceSymbol] + bits(DIST_EXTRA[distanceSymbol]);
          if (distance > outPos || outPos + length > expected) reject('archive_damaged');
          for (let k = 0; k < length; k++, outPos++) out[outPos] = out[outPos - distance];
        }
      }
    } else {
      reject('archive_damaged');
    }
  } while (!last);

  if (outPos !== expected) reject('archive_damaged');
  return out;
}

class Package {
  private readonly byName = new Map<string, ZipEntry>();
  private expanded = 0;

  constructor(
    private readonly bytes: Uint8Array,
    entries: ZipEntry[],
    private readonly directoryOffset: number,
  ) {
    for (const entry of entries) this.byName.set(entry.name, entry);
  }

  has(name: string): boolean {
    return this.byName.has(canonicalName(name));
  }

  /** Expands one part and returns it as text. Only UTF-8 XML is accepted. */
  text(name: string, whenMissing: RejectCode): string {
    const entry = this.byName.get(canonicalName(name));
    if (!entry) reject(whenMissing);
    if (entry.method !== 0 && entry.method !== 8) reject('archive_unsupported');
    if (entry.size === 0 || entry.size > MAX_PART_BYTES) reject('workbook_unsupported');
    this.expanded += entry.size;
    if (this.expanded > MAX_TOTAL_EXPANDED_BYTES) reject('workbook_unsupported');

    const bytes = this.bytes;
    const o = entry.localOffset;
    if (o + 30 > this.directoryOffset || u32(bytes, o) !== 0x04034b50) reject('archive_damaged');
    const nameLength = u16(bytes, o + 26);
    const start = o + 30 + nameLength + u16(bytes, o + 28);
    // The local header must name the same part the directory promised.
    let localName = '';
    for (let k = 0; k < nameLength; k++) localName += String.fromCharCode(bytes[o + 30 + k]);
    if (canonicalName(localName) !== entry.name) reject('archive_damaged');
    if (u16(bytes, o + 6) & 0x0001) reject('password_protected');
    if (start + entry.compressedSize > this.directoryOffset) reject('archive_damaged');
    const packed = bytes.subarray(start, start + entry.compressedSize);

    let raw: Uint8Array;
    if (entry.method === 0) {
      if (entry.compressedSize !== entry.size) reject('archive_damaged');
      raw = packed;
    } else {
      raw = inflate(packed, entry.size);
    }
    if (crc32(raw) !== entry.crc) reject('archive_damaged');

    // UTF-16 could hide a DOCTYPE from the checks below, so it is refused.
    if (raw.length >= 2 && ((raw[0] === 0xfe && raw[1] === 0xff) || (raw[0] === 0xff && raw[1] === 0xfe))) {
      reject('workbook_unsupported');
    }
    let text: string;
    try {
      text = new TextDecoder('utf-8', { fatal: true }).decode(raw);
    } catch {
      return reject('workbook_damaged');
    }
    return text;
  }
}

// ----------------------------------------------------------------- XML -----
// A small, strict reader for the XML Excel writes. No DTDs, no entity
// definitions, no CDATA, no processing instructions: a workbook has no use
// for them and they are how XML parsers get attacked.

interface XmlElement {
  ns: string;
  local: string;
  attrs: Map<string, string>;
}

interface XmlHandlers {
  open?(el: XmlElement, depth: number): void;
  text?(value: string, depth: number): void;
  close?(el: XmlElement, depth: number): void;
}

const XML_NAME = /^[A-Za-z_][A-Za-z0-9_.-]*(?::[A-Za-z_][A-Za-z0-9_.-]*)?$/;

function decodeEntities(raw: string): string {
  if (raw.indexOf('&') < 0) return raw;
  return raw.replace(/&([^;&]*);?/g, (whole, body: string) => {
    if (!whole.endsWith(';')) reject('workbook_damaged');
    switch (body) {
      case 'amp': return '&';
      case 'lt': return '<';
      case 'gt': return '>';
      case 'quot': return '"';
      case 'apos': return "'";
    }
    const match = /^#(?:x([0-9a-fA-F]{1,6})|([0-9]{1,7}))$/.exec(body);
    if (!match) reject('workbook_damaged');
    const point = match[1] ? parseInt(match[1], 16) : parseInt(match[2], 10);
    if (point === 0 || point > 0x10ffff || (point >= 0xd800 && point <= 0xdfff)) reject('workbook_damaged');
    return String.fromCodePoint(point);
  });
}

function parseXml(source: string, handlers: XmlHandlers): void {
  if (source.indexOf('\u0000') >= 0) reject('workbook_damaged');
  let text = source.charCodeAt(0) === 0xfeff ? source.slice(1) : source;
  if (text.startsWith('<?xml')) {
    const end = text.indexOf('?>');
    if (end < 0) reject('workbook_damaged');
    const declaration = text.slice(0, end);
    const encoding = /encoding\s*=\s*["']([^"']*)["']/.exec(declaration);
    if (encoding && encoding[1].toLowerCase() !== 'utf-8') reject('workbook_unsupported');
    text = text.slice(end + 2);
  }
  if (/<!DOCTYPE|<!ENTITY|<!\[CDATA\[|<\?/i.test(text)) reject('workbook_unsupported');

  const stack: { el: XmlElement; name: string; scope: Map<string, string> }[] = [];
  const rootScope = new Map<string, string>([['xml', 'http://www.w3.org/XML/1998/namespace']]);
  let pos = 0;
  let rootSeen = false;
  const length = text.length;

  while (pos < length) {
    const lt = text.indexOf('<', pos);
    const chunkEnd = lt < 0 ? length : lt;
    if (chunkEnd > pos) {
      const chunk = text.slice(pos, chunkEnd);
      if (stack.length === 0) {
        if (chunk.trim() !== '') reject('workbook_damaged');
      } else if (handlers.text) {
        handlers.text(decodeEntities(chunk), stack.length);
      }
    }
    if (lt < 0) break;
    if (text.startsWith('<!--', lt)) {
      const end = text.indexOf('-->', lt + 4);
      if (end < 0) reject('workbook_damaged');
      pos = end + 3;
      continue;
    }
    const gt = text.indexOf('>', lt);
    if (gt < 0) reject('workbook_damaged');
    if (text.charCodeAt(lt + 1) === 0x2f /* / */) {
      const name = text.slice(lt + 2, gt).trim();
      const top = stack.pop();
      if (!top || top.name !== name) reject('workbook_damaged');
      handlers.close?.(top.el, stack.length + 1);
      pos = gt + 1;
      continue;
    }

    // An attribute value may itself contain '>', so find the real end of tag.
    let cursor = lt + 1;
    let quote = 0;
    for (; cursor < length; cursor++) {
      const c = text.charCodeAt(cursor);
      if (quote) {
        if (c === quote) quote = 0;
      } else if (c === 0x22 || c === 0x27) {
        quote = c;
      } else if (c === 0x3e) {
        break;
      } else if (c === 0x3c) {
        reject('workbook_damaged');
      }
    }
    if (cursor >= length) reject('workbook_damaged');
    const selfClosing = text.charCodeAt(cursor - 1) === 0x2f;
    const body = text.slice(lt + 1, selfClosing ? cursor - 1 : cursor);
    pos = cursor + 1;

    const nameMatch = /^[^\s]+/.exec(body);
    if (!nameMatch || !XML_NAME.test(nameMatch[0])) reject('workbook_damaged');
    const name = nameMatch[0];
    if (stack.length === 0) {
      if (rootSeen) reject('workbook_damaged');
      rootSeen = true;
    }
    if (stack.length >= MAX_XML_DEPTH) reject('workbook_unsupported');

    const rawAttrs: [string, string][] = [];
    const attrPattern = /\s+([^\s=]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/y;
    attrPattern.lastIndex = name.length;
    let consumed = name.length;
    for (;;) {
      const match = attrPattern.exec(body);
      if (!match) break;
      if (!XML_NAME.test(match[1])) reject('workbook_damaged');
      if (rawAttrs.length >= MAX_ATTRIBUTES) reject('workbook_unsupported');
      const value = match[2] ?? match[3];
      if (value.indexOf('<') >= 0) reject('workbook_damaged');
      rawAttrs.push([match[1], decodeEntities(value)]);
      consumed = attrPattern.lastIndex;
    }
    if (body.slice(consumed).trim() !== '') reject('workbook_damaged');

    const parentScope = stack.length ? stack[stack.length - 1].scope : rootScope;
    let scope = parentScope;
    for (const [attr, value] of rawAttrs) {
      if (attr === 'xmlns' || attr.startsWith('xmlns:')) {
        if (scope === parentScope) scope = new Map(parentScope);
        scope.set(attr === 'xmlns' ? '' : attr.slice(6), value);
      }
    }
    const resolve = (qualified: string, isAttribute: boolean): [string, string] => {
      const colon = qualified.indexOf(':');
      if (colon < 0) return [isAttribute ? '' : scope.get('') ?? '', qualified];
      const ns = scope.get(qualified.slice(0, colon));
      if (ns === undefined) reject('workbook_damaged');
      return [ns, qualified.slice(colon + 1)];
    };
    const [ns, local] = resolve(name, false);
    const attrs = new Map<string, string>();
    for (const [attr, value] of rawAttrs) {
      if (attr === 'xmlns' || attr.startsWith('xmlns:')) continue;
      const [attrNs, attrLocal] = resolve(attr, true);
      const key = attrNs ? `{${attrNs}}${attrLocal}` : attrLocal;
      if (attrs.has(key)) reject('workbook_damaged');
      attrs.set(key, value);
    }
    const el: XmlElement = { ns, local, attrs };
    handlers.open?.(el, stack.length + 1);
    if (selfClosing) {
      handlers.close?.(el, stack.length + 1);
    } else {
      stack.push({ el, name, scope });
    }
  }
  if (stack.length !== 0 || !rootSeen) reject('workbook_damaged');
}

// ------------------------------------------------------------ workbook -----

// Excel writes one of two namespace families: the usual one, and the "Strict
// Open XML" one offered in Save As. Both describe the same workbook.
const MAIN_NS = new Set([
  'http://schemas.openxmlformats.org/spreadsheetml/2006/main',
  'http://purl.oclc.org/ooxml/spreadsheetml/main',
]);
const DOC_REL_NS = [
  'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
  'http://purl.oclc.org/ooxml/officeDocument/relationships',
];
const PACKAGE_REL_NS = 'http://schemas.openxmlformats.org/package/2006/relationships';
const CONTENT_TYPES_NS = 'http://schemas.openxmlformats.org/package/2006/content-types';
const WORKBOOK_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml';
const WORKSHEET_REL_TYPES = new Set(DOC_REL_NS.map((ns) => `${ns}/worksheet`));

function safePartPath(path: string): string {
  if (
    path === '' || path.length > 200 || path.includes('\\') || path.includes(':') ||
    path.includes('%') || path.includes('?') || path.includes('#')
  ) {
    reject('workbook_damaged');
  }
  const out: string[] = [];
  for (const segment of path.split('/')) {
    if (segment === '' || segment === '.' || segment === '..') reject('workbook_damaged');
    out.push(segment);
  }
  return out.join('/');
}

function findWorkbookPart(contentTypes: string): string {
  let workbook: string | null = null;
  let rootOk = false;
  parseXml(contentTypes, {
    open(el, depth) {
      if (depth === 1) {
        rootOk = el.ns === CONTENT_TYPES_NS && el.local === 'Types';
        return;
      }
      if (el.ns !== CONTENT_TYPES_NS) return;
      const type = (el.attrs.get('ContentType') ?? '').toLowerCase();
      // A macro-enabled workbook renamed to .xlsx still declares itself here.
      if (type.includes('macroenabled') || type.includes('vbaproject') || type.includes('activex')) {
        reject('macros');
      }
      if (type.includes('externallink')) reject('linked_workbook');
      if (el.local === 'Override' && type === WORKBOOK_TYPE.toLowerCase()) {
        const part = el.attrs.get('PartName') ?? '';
        if (workbook !== null || !part.startsWith('/')) reject('workbook_damaged');
        workbook = safePartPath(part.slice(1));
      }
    },
  });
  if (!rootOk) reject('not_a_workbook');
  // Templates, binary workbooks and other Office documents have no part of
  // the ordinary workbook type.
  if (workbook === null) reject('not_a_workbook');
  return workbook;
}

interface SheetRef {
  name: string;
  relationshipId: string;
}

function readSheetList(workbookXml: string): SheetRef[] {
  const sheets: SheetRef[] = [];
  let rootOk = false;
  let inSheets = false;
  parseXml(workbookXml, {
    open(el, depth) {
      if (depth === 1) {
        rootOk = MAIN_NS.has(el.ns) && el.local === 'workbook';
        return;
      }
      if (!MAIN_NS.has(el.ns)) return;
      if (depth === 2 && el.local === 'sheets') {
        inSheets = true;
      } else if (depth === 3 && inSheets && el.local === 'sheet') {
        const name = el.attrs.get('name') ?? '';
        let relationshipId = '';
        for (const ns of DOC_REL_NS) relationshipId ||= el.attrs.get(`{${ns}}id`) ?? '';
        if (name === '' || name.length > 31 || relationshipId === '') reject('workbook_damaged');
        if (sheets.length >= MAX_SHEETS) reject('workbook_unsupported');
        sheets.push({ name, relationshipId });
      }
    },
    close(el, depth) {
      if (depth === 2 && MAIN_NS.has(el.ns) && el.local === 'sheets') inSheets = false;
    },
  });
  if (!rootOk) reject('not_a_workbook');
  if (sheets.length === 0) reject('workbook_damaged');
  return sheets;
}

function findSheetPart(relsXml: string, relationshipId: string, workbookPart: string): string | null {
  let target: string | null = null;
  let found = false;
  parseXml(relsXml, {
    open(el, depth) {
      if (depth !== 2 || el.ns !== PACKAGE_REL_NS || el.local !== 'Relationship') return;
      if (el.attrs.get('Id') !== relationshipId) return;
      if (found) reject('workbook_damaged');
      found = true;
      // A chart sheet or macro sheet called Budget is not a worksheet.
      if (!WORKSHEET_REL_TYPES.has(el.attrs.get('Type') ?? '')) return;
      if ((el.attrs.get('TargetMode') ?? 'Internal') !== 'Internal') reject('linked_workbook');
      const raw = el.attrs.get('Target') ?? '';
      if (raw.startsWith('/')) {
        target = safePartPath(raw.slice(1));
      } else {
        const slash = workbookPart.lastIndexOf('/');
        const base = slash < 0 ? '' : workbookPart.slice(0, slash + 1);
        target = safePartPath(base + raw);
      }
    },
  });
  return target;
}

const CELL_REF = /^([A-Z]{1,3})([1-9][0-9]{0,6})$/;
const PLAIN_NUMBER = /^-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$/;

function readBudgetCells(sheetXml: string): Record<string, CellSnapshot> {
  const tracked = new Set(TRACKED_CELLS);
  const cells: Record<string, CellSnapshot> = {};
  let rootOk = false;
  let cellCount = 0;
  let inSheetData = false;
  // State of the tracked cell being read, if any.
  let current: string | null = null;
  let cellType = '';
  let formula: { form: 'plain' | 'shared' | 'array' | 'table'; text: string } | null = null;
  let value: string | null = null;
  let capture: 'f' | 'v' | null = null;

  parseXml(sheetXml, {
    open(el, depth) {
      if (depth === 1) {
        rootOk = MAIN_NS.has(el.ns) && el.local === 'worksheet';
        return;
      }
      if (!MAIN_NS.has(el.ns)) return;
      if (depth === 2 && el.local === 'sheetData') {
        inSheetData = true;
        return;
      }
      if (!inSheetData) return;
      if (depth === 4 && el.local === 'c') {
        if (++cellCount > MAX_CELLS) reject('workbook_unsupported');
        const ref = el.attrs.get('r') ?? '';
        // Excel always writes the address. Without it a cell's position is
        // implied by its neighbours, which this reader does not reconstruct.
        if (!CELL_REF.test(ref)) reject('workbook_unsupported');
        if (!tracked.has(ref)) return;
        if (ref in cells) reject('workbook_damaged');
        current = ref;
        cellType = el.attrs.get('t') ?? 'n';
        formula = null;
        value = null;
      } else if (depth === 5 && current !== null && el.local === 'f') {
        if (formula !== null) reject('workbook_damaged');
        const kind = el.attrs.get('t') ?? 'normal';
        formula = {
          form: kind === 'normal' ? 'plain' : kind === 'shared' ? 'shared' : kind === 'array' ? 'array' : 'table',
          text: '',
        };
        capture = 'f';
      } else if (depth === 5 && current !== null && el.local === 'v') {
        if (value !== null) reject('workbook_damaged');
        value = '';
        capture = 'v';
      }
    },
    text(chunk, depth) {
      if (capture === null || depth !== 5) return;
      if (capture === 'f' && formula) {
        formula.text += chunk;
        // Longer than anything this exercise can use: keep it bounded.
        if (formula.text.length > MAX_FORMULA_CHARS * 4) formula.text = formula.text.slice(0, MAX_FORMULA_CHARS * 4);
      } else if (capture === 'v' && value !== null && value.length < 64) {
        value += chunk;
      }
    },
    close(el, depth) {
      if (!MAIN_NS.has(el.ns)) return;
      if (depth === 2 && el.local === 'sheetData') {
        inSheetData = false;
      } else if (depth === 5 && (el.local === 'f' || el.local === 'v')) {
        capture = null;
      } else if (depth === 4 && el.local === 'c' && current !== null) {
        let snapshot: CellSnapshot;
        if (formula !== null) {
          snapshot = { kind: 'formula', form: formula.form, text: formula.text };
        } else if (value === null || value.trim() === '') {
          snapshot = cellType === 'inlineStr' ? { kind: 'text' } : { kind: 'empty' };
        } else if (cellType === 'n') {
          const literal = value.trim();
          const number = PLAIN_NUMBER.test(literal) ? Number(literal) : NaN;
          snapshot = Number.isFinite(number) ? { kind: 'number', value: number } : { kind: 'other' };
        } else if (cellType === 's' || cellType === 'str' || cellType === 'inlineStr') {
          snapshot = { kind: 'text' };
        } else {
          snapshot = { kind: 'other' };
        }
        cells[current] = snapshot;
        current = null;
      }
    },
  });
  if (!rootOk) reject('workbook_damaged');
  for (const ref of TRACKED_CELLS) if (!(ref in cells)) cells[ref] = { kind: 'empty' };
  return cells;
}

/** Sheet names are not case-sensitive in Excel, so "budget" is the Budget sheet. */
function isBudgetName(name: string): boolean {
  return name.trim().toLowerCase() === 'budget';
}

export function readBudgetWorkbook(bytes: Uint8Array): ReadResult {
  try {
    if (!(bytes instanceof Uint8Array) || bytes.length === 0) reject('empty');
    if (bytes.length > MAX_WORKBOOK_BYTES) reject('too_large');
    const { entries, directoryOffset } = readDirectory(bytes);
    refuseActiveContent(entries);
    const pkg = new Package(bytes, entries, directoryOffset);

    const workbookPart = findWorkbookPart(pkg.text('[Content_Types].xml', 'not_a_workbook'));
    const sheets = readSheetList(pkg.text(workbookPart, 'workbook_damaged'));
    const sheetNames = sheets.map((sheet) => sheet.name);
    const budget = sheets.filter((sheet) => isBudgetName(sheet.name));
    if (budget.length !== 1) {
      return { ok: true, snapshot: { sheetNames, budgetSheetName: null, cells: {} } };
    }

    const slash = workbookPart.lastIndexOf('/');
    const relsPart = slash < 0
      ? `_rels/${workbookPart}.rels`
      : `${workbookPart.slice(0, slash)}/_rels/${workbookPart.slice(slash + 1)}.rels`;
    const sheetPart = findSheetPart(pkg.text(relsPart, 'workbook_damaged'), budget[0].relationshipId, workbookPart);
    if (sheetPart === null) {
      return { ok: true, snapshot: { sheetNames, budgetSheetName: null, cells: {} } };
    }
    const cells = readBudgetCells(pkg.text(sheetPart, 'workbook_damaged'));
    return { ok: true, snapshot: { sheetNames, budgetSheetName: budget[0].name, cells } };
  } catch (error) {
    if (error instanceof Rejected) return { ok: false, code: error.code };
    // Anything unforeseen is a refusal, never a pass and never a crash.
    return { ok: false, code: 'workbook_damaged' };
  }
}
