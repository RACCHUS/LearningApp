// Decides which cells a total formula adds up, without calculating anything.
//
// This is not a formula engine. It understands one small family of formulas:
// cells and ranges joined by `+`, `SUM(...)` and brackets. For those, every
// reference contributes its cells once, so counting references is enough to
// say whether each amount is included exactly once. Any other construct is
// reported as `unsupported`, which the caller turns into "could not check",
// never into a pass.
//
// Like the reader, this file imports nothing and performs no I/O.

export type FormulaReading =
  /** `counts` maps a cell address such as "C2" to how often the formula adds it. */
  | { kind: 'additive'; counts: Map<string, number> }
  | { kind: 'external' }
  | { kind: 'unsupported' };

const MAX_FORMULA_CHARS = 256;
const MAX_RANGE_CELLS = 2000;
const MAX_TOKENS = 200;
const MAX_NESTING = 16;

type Token =
  | { t: 'cell'; col: number; row: number }
  | { t: 'sum' }
  | { t: '+' | ':' | ',' | '(' | ')' };

function columnNumber(letters: string): number {
  let n = 0;
  for (const ch of letters.toUpperCase()) n = n * 26 + (ch.charCodeAt(0) - 64);
  return n;
}

function columnLetters(n: number): string {
  let out = '';
  while (n > 0) {
    const r = (n - 1) % 26;
    out = String.fromCharCode(65 + r) + out;
    n = (n - 1 - r) / 26;
  }
  return out;
}

/** Returns null for anything outside the supported family. */
function tokenize(formula: string, ownSheet: string): Token[] | null {
  const tokens: Token[] = [];
  const own = ownSheet.trim().toLowerCase();
  let i = 0;
  while (i < formula.length) {
    const rest = formula.slice(i);
    const space = /^\s+/.exec(rest);
    if (space) {
      i += space[0].length;
      continue;
    }
    if (tokens.length >= MAX_TOKENS) return null;
    const ch = rest[0];
    if (ch === '+' || ch === ':' || ch === ',' || ch === '(' || ch === ')') {
      tokens.push({ t: ch });
      i += 1;
      continue;
    }
    // A reference to the Budget sheet itself (Budget!C2 or 'Budget'!C2) means
    // the same as the bare address. Any other sheet is outside this exercise.
    const qualified = /^(?:'((?:[^']|'')+)'|([A-Za-z_][A-Za-z0-9_.]*))!/.exec(rest);
    if (qualified) {
      const sheet = (qualified[1] !== undefined ? qualified[1].replace(/''/g, "'") : qualified[2]).trim().toLowerCase();
      if (sheet !== own) return null;
      i += qualified[0].length;
      const after = /^\$?([A-Za-z]{1,3})\$?([1-9][0-9]{0,6})(?![A-Za-z0-9_.(])/.exec(formula.slice(i));
      if (!after) return null;
      tokens.push({ t: 'cell', col: columnNumber(after[1]), row: Number(after[2]) });
      i += after[0].length;
      continue;
    }
    const cell = /^\$?([A-Za-z]{1,3})\$?([1-9][0-9]{0,6})(?![A-Za-z0-9_.(!])/.exec(rest);
    if (cell) {
      tokens.push({ t: 'cell', col: columnNumber(cell[1]), row: Number(cell[2]) });
      i += cell[0].length;
      continue;
    }
    const sum = /^SUM\s*(?=\()/i.exec(rest);
    if (sum) {
      tokens.push({ t: 'sum' });
      i += sum[0].length;
      continue;
    }
    return null;
  }
  return tokens;
}

export function readTotalFormula(text: string, ownSheet: string): FormulaReading {
  let formula = text.trim();
  if (formula.startsWith('=')) formula = formula.slice(1).trim();
  if (formula === '' || formula.length > MAX_FORMULA_CHARS) return { kind: 'unsupported' };
  // Square brackets only appear in references to other workbooks and tables.
  if (formula.includes('[') || formula.includes(']')) return { kind: 'external' };

  const tokens = tokenize(formula, ownSheet);
  if (tokens === null || tokens.length === 0) return { kind: 'unsupported' };

  const counts = new Map<string, number>();
  let pos = 0;
  let failed = false;

  const add = (col: number, row: number) => {
    const key = `${columnLetters(col)}${row}`;
    counts.set(key, (counts.get(key) ?? 0) + 1);
  };

  const area = (): void => {
    const first = tokens[pos];
    if (!first || first.t !== 'cell') {
      failed = true;
      return;
    }
    pos++;
    const colon = tokens[pos];
    if (!colon || colon.t !== ':') {
      add(first.col, first.row);
      return;
    }
    const second = tokens[pos + 1];
    if (!second || second.t !== 'cell') {
      failed = true;
      return;
    }
    pos += 2;
    const colFrom = Math.min(first.col, second.col);
    const colTo = Math.max(first.col, second.col);
    const rowFrom = Math.min(first.row, second.row);
    const rowTo = Math.max(first.row, second.row);
    if ((colTo - colFrom + 1) * (rowTo - rowFrom + 1) > MAX_RANGE_CELLS) {
      failed = true;
      return;
    }
    for (let col = colFrom; col <= colTo; col++) {
      for (let row = rowFrom; row <= rowTo; row++) add(col, row);
    }
  };

  const expression = (depth: number): void => {
    if (depth > MAX_NESTING) {
      failed = true;
      return;
    }
    // Excel accepts a leading plus sign, as in =+C2+C3.
    if (tokens[pos]?.t === '+') pos++;
    for (;;) {
      const token = tokens[pos];
      if (!token) {
        failed = true;
        return;
      }
      if (token.t === 'sum') {
        pos++;
        if (tokens[pos]?.t !== '(') {
          failed = true;
          return;
        }
        pos++;
        for (;;) {
          expression(depth + 1);
          if (failed) return;
          if (tokens[pos]?.t === ',') {
            pos++;
            continue;
          }
          break;
        }
        if (tokens[pos]?.t !== ')') {
          failed = true;
          return;
        }
        pos++;
      } else if (token.t === '(') {
        pos++;
        expression(depth + 1);
        if (failed) return;
        if (tokens[pos]?.t !== ')') {
          failed = true;
          return;
        }
        pos++;
      } else if (token.t === 'cell') {
        area();
        if (failed) return;
      } else {
        failed = true;
        return;
      }
      if (tokens[pos]?.t === '+') {
        pos++;
        continue;
      }
      return;
    }
  };

  expression(0);
  if (failed || pos !== tokens.length) return { kind: 'unsupported' };
  return { kind: 'additive', counts };
}
