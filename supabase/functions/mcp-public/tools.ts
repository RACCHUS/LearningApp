// The three public read-only tools, their argument checks, and the allowlist
// that decides which fields may leave the server. Anything the database
// returns that is not named here is dropped.

export const SERVER_NAME = 'learningapp-catalog';
export const SERVER_TITLE = 'LearningApp catalog (read-only pilot)';
export const SERVER_VERSION = '0.1.0';

/** Hard ceiling on one serialized tool result. */
export const MAX_RESULT_BYTES = 64_000;
export const MAX_TARGETS = 20;
export const MAX_OUTLINE_ENTRIES = 100;
export const MAX_SOURCES = 20;

export const INSTRUCTIONS =
  'Read-only catalog metadata from LearningApp: published study goals, their outline and the ' +
  'sources the outline was built from. There is no learner data, no practice questions or ' +
  'answers, and nothing here is a readiness score, grade or credential. LearningApp is not ' +
  'affiliated with the organisations named in the catalog; check the cited source for anything ' +
  'official.';

export const NOTICE =
  'Catalog metadata from LearningApp with its recorded sources. LearningApp is not affiliated ' +
  'with or endorsed by the organisations named. Not a readiness score, grade or credential.';

export const CATEGORIES = [
  'career',
  'academic_program',
  'certification',
  'licensure_exam',
  'standardized_exam',
  'curriculum_standard',
  'professional_license',
  'course',
] as const;

export const TOOL_NAMES = ['search_catalog', 'get_target_outline', 'get_target_sources'] as const;
export type ToolName = (typeof TOOL_NAMES)[number];

const SLUG = '^[a-z0-9][a-z0-9_-]{0,119}$';
const READ_ONLY = {
  readOnlyHint: true,
  destructiveHint: false,
  idempotentHint: true,
  openWorldHint: false,
};
const SLUG_ARGUMENT = {
  type: 'object',
  properties: {
    target_slug: {
      type: 'string',
      pattern: SLUG,
      description: 'The slug of a target, as returned by search_catalog.',
    },
  },
  required: ['target_slug'],
  additionalProperties: false,
};

export const TOOLS = [
  {
    name: 'search_catalog',
    title: 'Search the LearningApp catalog',
    description:
      'Find published study goals (certifications, exams, licences, programmes, careers, courses) in ' +
      "LearningApp's catalog. Only goals with a recorded source are listed. Returns slug, " +
      'title, category, issuer and catalog version. At most 20 results.',
    inputSchema: {
      type: 'object',
      properties: {
        query: {
          type: 'string',
          maxLength: 100,
          description: 'Words to look for in the title, issuer or summary. Omit to list goals.',
        },
        category: { type: 'string', enum: [...CATEGORIES] },
        limit: { type: 'integer', minimum: 1, maximum: MAX_TARGETS, default: 10 },
      },
      additionalProperties: false,
    },
    annotations: { title: 'Search the LearningApp catalog', ...READ_ONLY },
  },
  {
    name: 'get_target_outline',
    title: 'Get the outline of a study goal',
    description:
      'The published outline of one study goal: domains and objectives in reading order, with ' +
      'the weight and source citation recorded for each where there is one. Each entry has a ' +
      'number `n`; `parent` is the `n` of the entry above it. At most 100 entries.',
    inputSchema: SLUG_ARGUMENT,
    annotations: { title: 'Get the outline of a study goal', ...READ_ONLY },
  },
  {
    name: 'get_target_sources',
    title: 'Get the sources of a study goal',
    description:
      'The sources recorded for one study goal and its outline: publisher, title, edition, ' +
      'link, licence and the date the source was retrieved. At most 20 sources.',
    inputSchema: SLUG_ARGUMENT,
    annotations: { title: 'Get the sources of a study goal', ...READ_ONLY },
  },
];

export function isToolName(name: unknown): name is ToolName {
  return typeof name === 'string' && (TOOL_NAMES as readonly string[]).includes(name);
}

/** Returns a message for the caller's model, or null when the arguments are fine. */
export function validateArguments(tool: ToolName, args: Record<string, unknown>): string | null {
  const allowed = tool === 'search_catalog' ? ['query', 'category', 'limit'] : ['target_slug'];
  const extra = Object.keys(args).filter((key) => !allowed.includes(key));
  if (extra.length > 0) return `Unknown argument. Allowed: ${allowed.join(', ')}.`;

  if (tool === 'search_catalog') {
    const { query, category, limit } = args;
    if (query != null && (typeof query !== 'string' || query.length > 100)) {
      return 'query must be text of at most 100 characters.';
    }
    if (category != null && !(CATEGORIES as readonly unknown[]).includes(category)) {
      return `category must be one of: ${CATEGORIES.join(', ')}.`;
    }
    if (
      limit != null &&
      (typeof limit !== 'number' || !Number.isInteger(limit) || limit < 1 || limit > MAX_TARGETS)
    ) {
      return `limit must be a whole number from 1 to ${MAX_TARGETS}.`;
    }
    return null;
  }
  const slug = args.target_slug;
  if (typeof slug !== 'string' || !new RegExp(SLUG).test(slug)) {
    return 'target_slug must be a slug returned by search_catalog (lowercase letters, digits, hyphens).';
  }
  return null;
}

// --- Output allowlist -------------------------------------------------------

type Json = Record<string, unknown>;

function isObject(value: unknown): value is Json {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function text(value: unknown, max: number): string | undefined {
  return typeof value === 'string' && value.length > 0 ? value.slice(0, max) : undefined;
}

function count(value: unknown, max: number): number | undefined {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= max
    ? value
    : undefined;
}

function date(value: unknown): string | undefined {
  return typeof value === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : undefined;
}

function webLink(value: unknown): string | undefined {
  return typeof value === 'string' && value.length <= 500 && /^https?:\/\/[^\s]+$/i.test(value)
    ? value
    : undefined;
}

function list(value: unknown, max: number): Json[] {
  return Array.isArray(value) ? value.filter(isObject).slice(0, max) : [];
}

/** Copies only defined values, so absent fields stay absent. */
function compact(fields: Record<string, unknown>): Json {
  return Object.fromEntries(Object.entries(fields).filter(([, value]) => value !== undefined));
}

function target(raw: unknown): Json {
  const t = isObject(raw) ? raw : {};
  return compact({
    slug: text(t.slug, 120),
    title: text(t.title, 200),
    category: text(t.category, 40),
    issuer: text(t.issuer, 160),
    jurisdiction: text(t.jurisdiction, 80),
    version: text(t.version, 80),
    valid_from: date(t.valid_from),
    valid_until: date(t.valid_until),
  });
}

/**
 * Rebuilds a tool result from named fields only. Nothing is passed through:
 * a field the database adds later does not reach a caller until it is added
 * here.
 */
export function projectResult(tool: ToolName, raw: unknown): Json {
  const r = isObject(raw) ? raw : {};
  if (tool === 'search_catalog') {
    const targets = list(r.targets, MAX_TARGETS).map((t) =>
      compact({ ...target(t), summary: text(t.summary, 300) })
    );
    return {
      targets,
      returned: targets.length,
      more_available: r.more_available === true,
      notice: NOTICE,
    };
  }
  if (tool === 'get_target_outline') {
    const outline = list(r.outline, MAX_OUTLINE_ENTRIES).map((e) =>
      compact({
        n: count(e.n, MAX_OUTLINE_ENTRIES),
        parent: count(e.parent, MAX_OUTLINE_ENTRIES),
        depth: count(e.depth, 8),
        type: text(e.type, 24),
        code: text(e.code, 24),
        title: text(e.title, 160),
        importance: text(e.importance, 12),
        weight: typeof e.weight === 'number' && Number.isFinite(e.weight) ? e.weight : undefined,
        citation: text(e.citation, 160),
      })
    );
    return compact({
      target: target(r.target),
      outline,
      total_entries: count(r.total_entries, 100_000),
      truncated: r.truncated === true,
      notice: NOTICE,
    });
  }
  const versionSource = isObject(r.version_source)
    ? compact({
      title: text(r.version_source.title, 200),
      url: webLink(r.version_source.url),
      retrieved_on: date(r.version_source.retrieved_on),
    })
    : undefined;
  return compact({
    target: target(r.target),
    version_source: versionSource && versionSource.url ? versionSource : undefined,
    sources: list(r.sources, MAX_SOURCES)
      .map((s) =>
        compact({
          publisher: text(s.publisher, 160),
          title: text(s.title, 200),
          version: text(s.version, 80),
          url: webLink(s.url),
          license: text(s.license, 200),
          retrieved_on: date(s.retrieved_on),
          relationship: text(s.relationship, 40),
          applies_to: s.applies_to === 'target' || s.applies_to === 'outline' ? s.applies_to : undefined,
        })
      )
      .filter((s) => s.url !== undefined),
    notice: NOTICE,
  });
}
