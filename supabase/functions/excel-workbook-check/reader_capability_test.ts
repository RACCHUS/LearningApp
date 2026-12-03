// deno test --allow-read supabase/functions/excel-workbook-check/
//
// The three files that touch an uploaded workbook must stay unable to do
// anything but compute: no imports from outside this folder, no network, no
// environment, no files, no timers, no dynamic code. Edge Functions cannot
// start an isolated worker, so this is the boundary we do have, and this test
// is what keeps it from eroding by accident. It reads the source, with
// comments and string contents removed, and fails on any name that would give
// the reader a way out.
import { assertEquals } from 'jsr:@std/assert@1';

const HERE = new URL('.', import.meta.url);

const ALLOWED_IMPORTS: Record<string, string[]> = {
  'xlsx_reader.ts': [],
  'formula_check.ts': [],
  'assess.ts': ['./xlsx_reader.ts', './formula_check.ts'],
};

// Names that must not be used as a free identifier.
const FORBIDDEN = [
  'Deno', 'fetch', 'eval', 'Function', 'WebSocket', 'XMLHttpRequest', 'EventSource', 'globalThis', 'self',
  'window', 'setTimeout', 'setInterval', 'queueMicrotask', 'Worker', 'crypto', 'console', 'navigator',
  'process', 'require', 'WebAssembly', 'SharedArrayBuffer', 'Atomics', 'Reflect', 'Proxy', 'localStorage',
  'sessionStorage', 'caches', 'indexedDB', 'BroadcastChannel', 'MessageChannel', 'postMessage', 'Request',
  'Response', 'Blob', 'File', 'FileReader', 'URL', 'CompressionStream', 'DecompressionStream', 'Date',
  'performance', 'async', 'await', 'Promise',
];
const FREE_NAME = new RegExp(`(?<![\\w$.])(?:${FORBIDDEN.join('|')})\\b`, 'g');

// Reached through a value rather than by name: `x.constructor.constructor(..)`
// is a way to build code from text.
const FORBIDDEN_MEMBER = /\.\s*(?:constructor|__proto__|prototype)\b/;
// `value['name']`, as opposed to an array literal or an index by variable.
const MEMBER_BY_STRING = /[\w$)\]]\s*(?:\?\.)?\[\s*['"`]/;
const DYNAMIC_IMPORT = /\bimport\s*(?:\(|\.)/;

/** Source with comments removed and every string and template emptied. */
function codeOnly(source: string): string {
  let out = '';
  let i = 0;
  while (i < source.length) {
    const two = source.slice(i, i + 2);
    const ch = source[i];
    if (two === '//') {
      while (i < source.length && source[i] !== '\n') i++;
    } else if (two === '/*') {
      i = source.indexOf('*/', i + 2) + 2;
    } else if (ch === "'" || ch === '"' || ch === '`') {
      i++;
      while (i < source.length && source[i] !== ch) i += source[i] === '\\' ? 2 : 1;
      i++;
      out += ch + ch;
    } else {
      out += ch;
      i++;
    }
  }
  return out;
}

function importsOf(source: string): string[] {
  return [...source.matchAll(/^\s*(?:import|export)\b[^;]*?\bfrom\s+['"]([^'"]+)['"]/gm)].map((m) => m[1]);
}

/** Every way out this test knows, found in `code`. Empty: it can only compute. */
function escapes(code: string): string[] {
  const found = new Set<string>(code.match(FREE_NAME) ?? []);
  if (FORBIDDEN_MEMBER.test(code)) found.add('constructor or prototype access');
  if (MEMBER_BY_STRING.test(code)) found.add('member access by string');
  if (DYNAMIC_IMPORT.test(code)) found.add('dynamic import or import.meta');
  return [...found].sort();
}

for (const [file, allowed] of Object.entries(ALLOWED_IMPORTS)) {
  Deno.test(`${file} can only compute`, async () => {
    const source = await Deno.readTextFile(new URL(file, HERE));
    assertEquals(importsOf(source).sort(), [...allowed].sort(), 'imports');
    assertEquals(escapes(codeOnly(source)), []);
  });
}

Deno.test('the strip helper removes comments and string contents, and keeps code', () => {
  assertEquals(codeOnly("a = 'fetch'; // fetch\n/* eval */ b = `x${1}`;"), "a = ''; \n b = ``;");
});

Deno.test('the check itself catches each kind of escape', () => {
  const bad: Record<string, string> = {
    'const x = fetch;': 'fetch',
    'Deno.env.get("X")': 'Deno',
    'await import("./x.ts")': 'await',
    'import("./x.ts")': 'dynamic import or import.meta',
    'import.meta.url': 'dynamic import or import.meta',
    'new Function("return 1")': 'Function',
    'setTimeout(() => {}, 1)': 'setTimeout',
    'obj["constructor"]': 'member access by string',
    'x.constructor.constructor("return 1")()': 'constructor or prototype access',
    'x?.__proto__': 'constructor or prototype access',
    'new Date()': 'Date',
  };
  for (const [sample, expected] of Object.entries(bad)) {
    assertEquals(escapes(codeOnly(sample)).includes(expected), true, sample);
  }
  // Ordinary code is not flagged: an array of strings, an index by variable,
  // a class with a constructor, a property that merely shares a name.
  const fine = "class R { constructor(readonly code: string) {} }\nconst a = ['x', 'y']; cells[ref] = a[0]; row.self = 1;";
  assertEquals(escapes(codeOnly(fine)), []);
});
