// Pure USAJOBS request and response handling for usajobs-search, free of
// network and Supabase imports so it can be unit tested with `deno test`.
// API: https://developer.usajobs.gov/api-reference/get-api-search (headers
// Host, User-Agent = the key's email, Authorization-Key; read 2026-12-10).

export const USAJOBS_HOST = 'data.usajobs.gov';
export const MAX_RESULTS = 5;

export interface FederalJob {
  title: string;
  organization: string;
  location: string;
  closes_on: string | null;
  url: string;
}

export interface SearchAnswer {
  jobs: FederalJob[];
  total: number;
  search_url: string;
}

/** A job title or career name: letters, digits, spaces and a few marks. */
export function cleanKeyword(raw: unknown): string | null {
  if (typeof raw !== 'string') return null;
  const text = raw.replace(/\s+/g, ' ').trim();
  if (text.length < 2 || text.length > 80) return null;
  if (!/^[\p{L}\p{N} .,'&()\/-]+$/u.test(text)) return null;
  return text;
}

/** The listing page on usajobs.gov for the same words (always shown). */
export function searchPageUrl(keyword: string): string {
  return `https://www.usajobs.gov/search/results/?k=${encodeURIComponent(keyword)}`;
}

export function apiRequest(keyword: string, apiKey: string, userAgent: string): Request {
  const url = new URL(`https://${USAJOBS_HOST}/api/Search`);
  url.searchParams.set('Keyword', keyword);
  url.searchParams.set('ResultsPerPage', String(MAX_RESULTS));
  url.searchParams.set('WhoMayApply', 'public');
  return new Request(url, {
    headers: {
      Host: USAJOBS_HOST,
      'User-Agent': userAgent,
      'Authorization-Key': apiKey,
    },
  });
}

function text(value: unknown, max: number): string {
  return typeof value === 'string' ? value.replace(/\s+/g, ' ').trim().slice(0, max) : '';
}

/** Only links to a posting on usajobs.gov itself, over https. */
export function postingUrl(value: unknown): string | null {
  if (typeof value !== 'string') return null;
  try {
    const url = new URL(value);
    if (url.protocol !== 'https:' || url.username || url.password || url.port) return null;
    if (url.hostname !== 'www.usajobs.gov' && url.hostname !== 'usajobs.gov') return null;
    return url.href;
  } catch {
    return null;
  }
}

function day(value: unknown): string | null {
  const s = text(value, 40);
  return /^\d{4}-\d{2}-\d{2}/.test(s) ? s.slice(0, 10) : null;
}

/** The few fields the app shows; anything malformed is left out. */
export function parseSearch(body: unknown, keyword: string): SearchAnswer {
  const result = (body as { SearchResult?: Record<string, unknown> } | null)?.SearchResult ?? {};
  const items = Array.isArray(result.SearchResultItems) ? result.SearchResultItems : [];
  const jobs: FederalJob[] = [];
  for (const item of items) {
    const d = (item as { MatchedObjectDescriptor?: Record<string, unknown> })?.MatchedObjectDescriptor;
    if (!d) continue;
    const url = postingUrl(d.PositionURI);
    const title = text(d.PositionTitle, 160);
    if (!url || !title) continue;
    jobs.push({
      title,
      organization: text(d.OrganizationName, 160) || text(d.DepartmentName, 160),
      location: text(d.PositionLocationDisplay, 160),
      closes_on: day(d.ApplicationCloseDate),
      url,
    });
    if (jobs.length === MAX_RESULTS) break;
  }
  const total = Number(result.SearchResultCountAll);
  return {
    jobs,
    total: Number.isFinite(total) && total >= 0 ? Math.floor(total) : jobs.length,
    search_url: searchPageUrl(keyword),
  };
}

/** The switch, from the public snapshot: on only when enabled and release-ready. */
export function switchOn(snapshot: unknown, key: string): boolean {
  const entry = (snapshot as Record<string, unknown> | null)?.[key] as
    | { enabled?: unknown; release_ready?: unknown }
    | undefined;
  if (!entry || entry.enabled !== true) return false;
  return entry.release_ready === undefined || entry.release_ready === true;
}
