// managed-ai-generate: free AI lesson generation for signed-in learners, on
// LearningApp's own provider keys, while the allowance lasts. Providers:
//   * Claude (Anthropic), paid from the owner's Claude Max API credit within
//     a spend ceiling per credit cycle (switch ai.managed_claude, OFF by
//     default; docs/product/CLAUDE_MANAGED_AI_PLAN.md);
//   * Gemini on a free-tier key (no billing, so Google caps spend at $0).
// Order: private.ai_claude_settings.provider_order (Claude first by default).
//
// Secrets (supabase secrets set ...), each optional; a provider without its
// key is skipped:
//   ANTHROPIC_API_KEY - Console key in the LearningApp workspace
//                       (set with tool/set_anthropic_secret.ps1).
//   GEMINI_API_KEY    - Google AI Studio project WITHOUT billing.
// Optional: GEMINI_MODEL (default gemini-flash-latest), ANTHROPIC_BASE_URL
// (local tests against a stub only).
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are provided
// by the platform.
//
// Every call is admitted in SQL first (public.ai_managed_admit): switch on,
// not paused, under the shared and per-learner daily caps. A Claude call is
// also reserved against the spend ceiling (public.ai_claude_reserve) and
// settled with its real usage afterwards. With the switches OFF nothing
// reaches a provider. Prompts and replies are never stored or logged; each
// reply's provider, exact model and date are recorded as a receipt
// (public.ai_managed_record_generation) whose id goes back to the app, so a
// saved lesson can say who wrote it (content builder plan P1c).
import { createClient } from 'jsr:@supabase/supabase-js@2.49.4';
import { DEFAULT_MODEL as DEFAULT_GEMINI_MODEL, generateWithGemini, MAX_PROMPT_CHARS } from './gemini.ts';
import { generateWithClaude } from './claude.ts';
import { recordGeneration, type Rpc, runProviders } from './providers.ts';
import { isOutsideClientToken } from '../_shared/outside_client.ts';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status, headers: cors });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (req.method !== 'POST') return reply(405, { code: 'method_not_allowed' });

  const url = Deno.env.get('SUPABASE_URL')!;
  const authHeader = req.headers.get('Authorization') ?? '';
  // A token issued to an outside client is confined to the signed-in MCP
  // tools. Refused before anything is looked up or counted.
  if (isOutsideClientToken(authHeader)) return reply(403, { code: 'outside_client_not_allowed' });
  const asUser = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false },
  });
  const { data: userData } = await asUser.auth.getUser();
  const userId = userData?.user?.id;
  if (!userId) return reply(401, { code: 'not_signed_in' });

  let prompt = '';
  try {
    const body = await req.json();
    prompt = typeof body?.prompt === 'string' ? body.prompt : '';
  } catch {
    prompt = '';
  }
  if (!prompt.trim() || prompt.length > MAX_PROMPT_CHARS) {
    return reply(400, { code: 'bad_prompt' });
  }

  const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
  const { data: admit, error: admitError } = await admin.rpc('ai_managed_admit', {
    p_user: userId,
  });
  if (admitError) {
    console.error('ai_managed_admit failed', admitError.code);
    return reply(503, { code: 'unavailable' });
  }
  if (!admit?.ok) {
    const code = String(admit?.code ?? 'unavailable');
    const status = code === 'off' ? 503 : 429;
    return reply(status, { code, resumes_at: admit?.resumes_at ?? null });
  }

  const refund = async () => {
    const { error } = await admin.rpc('ai_managed_refund', { p_user: userId });
    if (error) console.error('ai_managed_refund failed', error.code);
  };

  const geminiKey = Deno.env.get('GEMINI_API_KEY') || undefined;
  const geminiModel = Deno.env.get('GEMINI_MODEL') || DEFAULT_GEMINI_MODEL;
  const claudeKey = Deno.env.get('ANTHROPIC_API_KEY') || undefined;
  const rpc: Rpc = async (fn, args) => {
    const { data, error } = await admin.rpc(fn, args);
    return { data, error: error ? { code: error.code } : null };
  };
  const outcome = await runProviders({
    rpc,
    userId,
    prompt,
    claudeKey,
    geminiKey,
    geminiModel,
    callClaude: (text, options) =>
      generateWithClaude(text, {
        apiKey: claudeKey!,
        baseURL: Deno.env.get('ANTHROPIC_BASE_URL') || undefined,
        ...options,
      }),
    callGemini: (text) => generateWithGemini(text, { apiKey: geminiKey!, model: geminiModel }),
  });

  if (outcome.ok) {
    // Who wrote it, kept server-side; the app sends the id back on save.
    const generationId = await recordGeneration(rpc, userId, outcome);
    // Counts only: no prompt, reply or user id in logs.
    console.log('managed ai', { ok: true, provider: outcome.provider });
    return reply(200, {
      text: outcome.text,
      provider: outcome.provider,
      model: outcome.model,
      generation_id: generationId,
      remaining_today: admit.remaining_today,
    });
  }

  console.log('managed ai', { ok: false, code: outcome.code });
  if (outcome.refund) await refund();
  return reply(outcome.status, {
    code: outcome.code,
    resumes_at: outcome.resumesAt ?? null,
    retry_after: outcome.retryAfter ?? null,
  });
});
