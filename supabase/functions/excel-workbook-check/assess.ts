// Turns a workbook snapshot into the result of the Budget exercise.
//
// Checker version 2 of exercise `excel-budget-total-v1`. The amounts it
// compares against are the ones the server issued for this attempt; nothing
// the learner's file claims about itself (a cached total, a property) is
// believed. Imports nothing but the two capability-free neighbours.
//
// Outcomes:
//   pass          every criterion holds. Counts as evidence.
//   fail          the workbook is in order but the total is not a formula that
//                 adds each amount once. Counts as evidence.
//   setup         something to put right first (wrong sheet name, different
//                 numbers, no total yet). Says nothing about the skill.
//   inconclusive  the total uses something this check cannot verify.
//   rejected      the file could not be opened safely or is not a workbook.
// Only pass and fail are evidence. The other three never are.

import { type ReadResult, TRACKED_CELLS } from './xlsx_reader.ts';
import { readTotalFormula } from './formula_check.ts';

export const EXERCISE_ID = 'excel-budget-total-v1';
export const CHECKER_VERSION = 2;

export type Outcome = 'pass' | 'fail' | 'setup' | 'inconclusive' | 'rejected';

export const CRITERIA = ['sheet', 'amounts', 'formula', 'range'] as const;
export type CriterionId = typeof CRITERIA[number];

export interface Criterion {
  id: CriterionId;
  /** null: not reached, because an earlier criterion did not hold. */
  passed: boolean | null;
}

export interface Assessment {
  outcome: Outcome;
  /** Stable code the app turns into a hint. Never contains workbook content. */
  code: string;
  criteria: Criterion[];
}

const AMOUNT_CELLS = TRACKED_CELLS.filter((ref) => ref !== 'C10');
const TOTAL_CELL = 'C10';

function result(outcome: Outcome, code: string, passed: number, failedAt = true): Assessment {
  return {
    outcome,
    code,
    criteria: CRITERIA.map((id, index) => ({
      id,
      passed: index < passed ? true : index === passed && failedAt ? false : null,
    })),
  };
}

/** The server's amounts for this attempt: exactly C2..C9, finite numbers. */
export function validExpectedInputs(value: unknown): value is Record<string, number> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return false;
  const keys = Object.keys(value);
  if (keys.length !== AMOUNT_CELLS.length) return false;
  return AMOUNT_CELLS.every((ref) => {
    const amount = (value as Record<string, unknown>)[ref];
    return typeof amount === 'number' && Number.isFinite(amount);
  });
}

export function assessBudgetWorkbook(read: ReadResult, expected: Record<string, number>): Assessment {
  if (!validExpectedInputs(expected)) throw new Error('invalid server inputs');
  if (!read.ok) {
    return { outcome: 'rejected', code: read.code, criteria: CRITERIA.map((id) => ({ id, passed: null })) };
  }
  const { snapshot } = read;
  if (snapshot.budgetSheetName === null) return result('setup', 'sheet_missing', 0);

  let anyEmpty = false;
  let anyText = false;
  let anyFormula = false;
  let anyOther = false;
  let anyDifferent = false;
  for (const ref of AMOUNT_CELLS) {
    const cell = snapshot.cells[ref] ?? { kind: 'empty' };
    if (cell.kind === 'empty') anyEmpty = true;
    else if (cell.kind === 'text') anyText = true;
    else if (cell.kind === 'formula') anyFormula = true;
    else if (cell.kind === 'other') anyOther = true;
    else if (cell.value !== expected[ref]) anyDifferent = true;
  }
  if (anyEmpty) return result('setup', 'amounts_missing', 1);
  if (anyText) return result('setup', 'amounts_text', 1);
  if (anyFormula) return result('setup', 'amounts_formula', 1);
  if (anyOther) return result('setup', 'amounts_not_numbers', 1);
  if (anyDifferent) return result('setup', 'amounts_different', 1);

  const total = snapshot.cells[TOTAL_CELL] ?? { kind: 'empty' };
  if (total.kind === 'empty') return result('setup', 'total_missing', 2);
  // A typed number in the total cell is the mistake this exercise is about.
  if (total.kind !== 'formula') return result('fail', 'total_typed', 2);
  if (total.form !== 'plain') return result('inconclusive', 'formula_unsupported', 3, false);

  const reading = readTotalFormula(total.text, snapshot.budgetSheetName);
  if (reading.kind === 'external') return result('inconclusive', 'formula_external', 3, false);
  if (reading.kind === 'unsupported') return result('inconclusive', 'formula_unsupported', 3, false);

  const amounts = new Set(AMOUNT_CELLS);
  let outside = false;
  let repeated = false;
  for (const [ref, count] of reading.counts) {
    if (!amounts.has(ref)) outside = true;
    else if (count > 1) repeated = true;
  }
  const missing = AMOUNT_CELLS.some((ref) => !reading.counts.has(ref));
  if (reading.counts.has(TOTAL_CELL)) return result('fail', 'range_includes_total', 3);
  if (outside) return result('fail', 'range_extra_cells', 3);
  if (missing) return result('fail', 'range_missing_rows', 3);
  if (repeated) return result('fail', 'range_counted_twice', 3);
  return result('pass', 'ok', 4);
}
