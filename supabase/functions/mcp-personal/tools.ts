// The three signed-in read-only tools, their argument checks, and the
// allowlist that decides which fields may leave the server. Anything the
// database returns that is not named here is dropped.
//
// No tool takes a user, account, email or row id: the person is whoever the
// verified token says, and nothing else.

export const SERVER_NAME = 'learningapp-my-study';
export const SERVER_TITLE = 'LearningApp: my study (read-only pilot)';
export const SERVER_VERSION = '0.1.0';

/** Hard ceiling on one serialized tool result. */
export const MAX_RESULT_BYTES = 16_000;
export const MAX_GOALS = 20;
export const MAX_WITHIN_DAYS = 30;

export const INSTRUCTIONS =
  "Read-only summaries of the signed-in person's own study in LearningApp: their goals, how " +
  'much they have studied, and how many reviews are due. Counts and dates only: no practice ' +
  'questions, answers or card text, and nothing here is a readiness score, a grade, an exam ' +
  'result or a credential. Nothing can be changed through this connection.';

export const NOTICE =
  "The signed-in person's own study activity in LearningApp. Practice counts only: not a " +
  'readiness score, grade, exam result or credential.';

export const TOOL_NAMES = ['list_my_goals', 'get_my_progress_summary', 'list_my_due_reviews'] as const;
export type ToolName = (typeof TOOL_NAMES)[number];

const READ_ONLY = {
  readOnlyHint: true,
  destructiveHint: false,
  idempotentHint: true,
  openWorldHint: false,
};

export const TOOLS = [
  {
    name: 'list_my_goals',
    title: 'List my study goals',
    description:
      "The signed-in person's study goals in LearningApp: the name they gave each one, what " +
      'kind it is, when they started and last used it, and the catalog entry it follows where ' +
      'there is one. At most 20 goals.',
    inputSchema: {
      type: 'object',
      properties: {
        include_archived: {
          type: 'boolean',
          default: false,
          description: 'Also list goals the person has archived.',
        },
        limit: { type: 'integer', minimum: 1, maximum: MAX_GOALS, default: 10 },
      },
      additionalProperties: false,
    },
    annotations: { title: 'List my study goals', ...READ_ONLY },
  },
  {
    name: 'get_my_progress_summary',
    title: 'Summarise my study activity',
    description:
      "Counts of the signed-in person's own study: days and minutes active in the last 7 and " +
      '30 days, lessons completed, how many concepts sit in each practice band, and review ' +
      'totals. Practice activity only; not a readiness score or a grade.',
    inputSchema: { type: 'object', properties: {}, additionalProperties: false },
    annotations: { title: 'Summarise my study activity', ...READ_ONLY },
  },
  {
    name: 'list_my_due_reviews',
    title: 'Count my due reviews',
    description:
      'How many of the signed-in person\'s reviews are due now and how many fall due in the ' +
      'next days, by kind of review item, with the earliest dates. Counts only: never the ' +
      'text of a card, question or answer.',
    inputSchema: {
      type: 'object',
      properties: {
        within_days: {
          type: 'integer',
          minimum: 0,
          maximum: MAX_WITHIN_DAYS,
          default: 7,
          description: 'How many days ahead to count upcoming reviews.',
        },
      },
      additionalProperties: false,
    },
    annotations: { title: 'Count my due reviews', ...READ_ONLY },
  },
];

export function isToolName(name: unknown): name is ToolName {
  return typeof name === 'string' && (TOOL_NAMES as readonly string[]).includes(name);
}

function wholeNumber(value: unknown, min: number, max: number): boolean {
  return typeof value === 'number' && Number.isInteger(value) && value >= min && value <= max;
}

/** Returns a message for the caller's model, or null when the arguments are fine. */
export function validateArguments(tool: ToolName, args: Record<string, unknown>): string | null {
  const allowed = tool === 'list_my_goals'
    ? ['include_archived', 'limit']
    : tool === 'list_my_due_reviews'
    ? ['within_days']
    : [];
  const extra = Object.keys(args).filter((key) => !allowed.includes(key));
  if (extra.length > 0) {
    return allowed.length > 0
      ? `Unknown argument. Allowed: ${allowed.join(', ')}.`
      : 'This tool takes no arguments.';
  }
  if (tool === 'list_my_goals') {
    if (args.include_archived !== undefined && typeof args.include_archived !== 'boolean') {
      return 'include_archived must be true or false.';
    }
    if (args.limit !== undefined && !wholeNumber(args.limit, 1, MAX_GOALS)) {
      return `limit must be a whole number from 1 to ${MAX_GOALS}.`;
    }
  }
  if (tool === 'list_my_due_reviews') {
    if (args.within_days !== undefined && !wholeNumber(args.within_days, 0, MAX_WITHIN_DAYS)) {
      return `within_days must be a whole number from 0 to ${MAX_WITHIN_DAYS}.`;
    }
  }
  return null;
}

// --- Output allowlist -------------------------------------------------------

type Json = Record<string, unknown>;

const GOAL_KINDS = ['target', 'path', 'course', 'module', 'lesson', 'concept', 'studySet'];
const REVIEW_KINDS = ['term', 'question', 'concept', 'flashcard', 'word_skill'];
const MAX_COUNT = 10_000_000;

function isObject(value: unknown): value is Json {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function text(value: unknown, max: number): string | undefined {
  return typeof value === 'string' && value.length > 0 ? value.slice(0, max) : undefined;
}

function oneOf(value: unknown, allowed: readonly string[]): string | undefined {
  return typeof value === 'string' && allowed.includes(value) ? value : undefined;
}

function count(value: unknown, max = MAX_COUNT): number | undefined {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= max
    ? value
    : undefined;
}

function date(value: unknown): string | undefined {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : undefined;
}

function slug(value: unknown): string | undefined {
  return typeof value === 'string' && /^[a-z0-9][a-z0-9_-]{0,119}$/.test(value) ? value : undefined;
}

function list(value: unknown, max: number): Json[] {
  return Array.isArray(value) ? value.filter(isObject).slice(0, max) : [];
}

/** Copies only defined values, so absent fields stay absent. */
function compact(fields: Record<string, unknown>): Json {
  return Object.fromEntries(Object.entries(fields).filter(([, value]) => value !== undefined));
}

function counts(raw: unknown, names: readonly string[]): Json {
  const source = isObject(raw) ? raw : {};
  return compact(Object.fromEntries(names.map((name) => [name, count(source[name])])));
}

/**
 * Rebuilds a tool result from named fields only. Nothing is passed through:
 * a field the database adds later does not reach a caller until it is added
 * here.
 */
export function projectResult(tool: ToolName, raw: unknown): Json {
  const r = isObject(raw) ? raw : {};
  if (tool === 'list_my_goals') {
    const goals = list(r.goals, MAX_GOALS).map((g) =>
      compact({
        name: text(g.name, 120),
        kind: oneOf(g.kind, GOAL_KINDS),
        archived: g.archived === true,
        started_on: date(g.started_on),
        last_active_on: date(g.last_active_on),
        catalog_slug: slug(g.catalog_slug),
        catalog_title: text(g.catalog_title, 200),
        catalog_version: text(g.catalog_version, 80),
      })
    );
    return {
      goals,
      returned: goals.length,
      more_available: r.more_available === true,
      notice: NOTICE,
    };
  }
  if (tool === 'get_my_progress_summary') {
    const activity = isObject(r.activity) ? r.activity : {};
    return compact({
      active_goals: count(r.active_goals, 10_000),
      activity: compact({
        ...counts(activity, [
          'active_days_last_7',
          'active_days_last_30',
          'active_minutes_last_7',
          'active_minutes_last_30',
          'lessons_completed',
        ]),
        last_active_on: date(activity.last_active_on),
      }),
      concepts: counts(r.concepts, [
        'tracked',
        'needs_reinforcement',
        'developing',
        'well_retained',
        'well_established',
        'unassessed',
      ]),
      reviews: counts(r.reviews, ['scheduled', 'due_now', 'completed_reviews']),
      notice: NOTICE,
    });
  }
  return compact({
    due_now: count(r.due_now),
    upcoming: count(r.upcoming),
    within_days: count(r.within_days, MAX_WITHIN_DAYS),
    by_kind: list(r.by_kind, REVIEW_KINDS.length)
      .map((k) =>
        compact({
          kind: oneOf(k.kind, REVIEW_KINDS),
          due_now: count(k.due_now),
          upcoming: count(k.upcoming),
        })
      )
      .filter((k) => k.kind !== undefined),
    oldest_due_on: date(r.oldest_due_on),
    next_due_on: date(r.next_due_on),
    notice: NOTICE,
  });
}
