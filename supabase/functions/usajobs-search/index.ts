// usajobs-search (next steps NS-8): open federal jobs from USAJOBS for a
// career name, for the occupation page and Put it to use. Anyone may ask,
// guests included: it returns public job postings and stores nothing.
//
// Secrets (supabase secrets set ...), both needed; without them the answer is
// 503 not_configured and the app shows only a link to USAJOBS:
//   USAJOBS_API_KEY     - the owner's free key (https://developer.usajobs.gov/apirequest/)
//   USAJOBS_USER_AGENT  - the email address the key was requested with
// SUPABASE_URL and SUPABASE_ANON_KEY are provided by the platform.
//
// Gate: content.federal_jobs, read from the public switch snapshot on every
// call (OFF: 503 off, and USAJOBS is never contacted). The privileged key is
// not used. Only the career name goes to USAJOBS; no learner data, no logs
// of what was searched. Answers are cached for 30 minutes per instance.
import { createClient } from 'jsr:@supabase/supabase-js@2.49.4';
import { apiRequest, cleanKeyword, parseSearch, searchPageUrl, SearchAnswer, switchOn } from './usajobs.ts';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const CACHE_MS = 30 * 60 * 1000;
const cache = new Map<string, { at: number; answer: SearchAnswer }>();

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status, headers: cors });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (req.method !== 'POST') return reply(405, { code: 'method_not_allowed' });

  let keyword: string | null = null;
  try {
    keyword = cleanKeyword((await req.json())?.keyword);
  } catch {
    keyword = null;
  }
  if (!keyword) return reply(400, { code: 'bad_keyword' });

  const publicDb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    auth: { persistSession: false },
  });
  const { data: snapshot, error } = await publicDb.rpc('get_site_feature_snapshot');
  if (error) return reply(503, { code: 'unavailable', search_url: searchPageUrl(keyword) });
  if (!switchOn(snapshot, 'content.federal_jobs')) {
    return reply(503, { code: 'off', search_url: searchPageUrl(keyword) });
  }

  const apiKey = Deno.env.get('USAJOBS_API_KEY');
  const userAgent = Deno.env.get('USAJOBS_USER_AGENT');
  if (!apiKey || !userAgent) {
    return reply(503, { code: 'not_configured', search_url: searchPageUrl(keyword) });
  }

  const cacheKey = keyword.toLowerCase();
  const hit = cache.get(cacheKey);
  if (hit && Date.now() - hit.at < CACHE_MS) return reply(200, { ...hit.answer });

  try {
    const response = await fetch(apiRequest(keyword, apiKey, userAgent), {
      signal: AbortSignal.timeout(8000),
    });
    if (!response.ok) {
      console.error('usajobs status', response.status);
      return reply(502, { code: 'upstream', search_url: searchPageUrl(keyword) });
    }
    const answer = parseSearch(await response.json(), keyword);
    if (cache.size > 500) cache.clear();
    cache.set(cacheKey, { at: Date.now(), answer });
    return reply(200, { ...answer });
  } catch {
    console.error('usajobs unreachable');
    return reply(502, { code: 'upstream', search_url: searchPageUrl(keyword) });
  }
});
