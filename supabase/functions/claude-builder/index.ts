// claude-builder: the owner's content builder sends Message Batches to
// Claude at half price (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §3).
//
// Callers: only the service role (the owner's GitHub Actions build workflow
// holds that key). Send the key as both `apikey` and `Authorization: Bearer`:
// the gateway drops a `Bearer sb_...` secret key and passes on the role of
// the `apikey` instead, while a legacy service_role JWT passes as it is. The caller's key is used for every database call, and
// every builder database function is granted to the service role alone, so
// anyone else is refused before anything is reserved or sent.
//
// Gates: ai.claude AND ai.claude_content_builder (both OFF by default) for
// `submit`. `status`, `results`, `cancel` and `release` work with the
// switches OFF: they cost nothing and keep the spend ledger right.
//
// Spend: each batch reserves its worst case in the same credit-cycle ledger
// and ceiling as free AI before it is sent, and settles its real usage when
// the results are read.
//
// Secret: ANTHROPIC_API_KEY (already set for managed-ai-generate). Optional:
// ANTHROPIC_BASE_URL (local tests against a stub only).
// SUPABASE_URL is provided by the platform.
//
// Body (JSON):
//   {"action":"submit","label":"...","requests":[{"custom_id":"...","params":{...}}]}
//   {"action":"status"|"results"|"cancel"|"release","batch":"<uuid>"}
import Anthropic from 'npm:@anthropic-ai/sdk@1.18.0';
import { createClient } from 'jsr:@supabase/supabase-js@2.49.4';
import { type BatchApi, type BatchInfo, type BatchResultLine, handleBuilder } from './builder.ts';

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status });
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return reply(405, { code: 'method_not_allowed' });

  const bearer = (req.headers.get('Authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const callerKey = bearer || (req.headers.get('apikey') ?? '').trim();
  if (!callerKey) return reply(401, { code: 'no_key' });

  const db = createClient(Deno.env.get('SUPABASE_URL')!, callerKey, {
    auth: { persistSession: false },
  });
  const rpc = async (fn: string, args?: Record<string, unknown>) => {
    const { data, error, status } = await db.rpc(fn, args ?? {});
    return {
      data,
      error: error ? { code: error.code } : null,
      denied: !!error && (error.code === '42501' || status === 401 || status === 403),
    };
  };

  const apiKey = Deno.env.get('ANTHROPIC_API_KEY') || undefined;
  let batches: BatchApi | null = null;
  if (apiKey) {
    const client = new Anthropic({
      apiKey,
      baseURL: Deno.env.get('ANTHROPIC_BASE_URL') || undefined,
      timeout: 120_000,
    });
    batches = {
      // One attempt: a retry after a lost answer could create a second batch.
      create: async (requests) =>
        (await client.messages.batches.create(
          // deno-lint-ignore no-explicit-any
          { requests: requests as any },
          { maxRetries: 0 },
        )) as unknown as BatchInfo,
      retrieve: async (id) => (await client.messages.batches.retrieve(id)) as unknown as BatchInfo,
      cancel: async (id) => (await client.messages.batches.cancel(id)) as unknown as BatchInfo,
      results: async function* (id) {
        for await (const line of await client.messages.batches.results(id)) {
          yield line as unknown as BatchResultLine;
        }
      },
    };
  }

  let body: unknown = null;
  try {
    body = await req.json();
  } catch {
    body = null;
  }

  const outcome = await handleBuilder(body, { rpc, batches });
  // Counts only: no prompts, results or keys in logs.
  const action = (body as Record<string, unknown> | null)?.action;
  console.log('claude builder', {
    action: ['submit', 'status', 'results', 'cancel', 'release'].includes(String(action)) ? action : 'other',
    status: outcome.status,
    code: outcome.body.code ?? null,
  });
  return reply(outcome.status, outcome.body);
});
