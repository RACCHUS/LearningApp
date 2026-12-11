# Builds of the Claude content builder

One folder per build (`content/builds/<slug>/`). Plan: `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md`. Tool: `tool/claude_builder.py`.

| Path | What it is |
|---|---|
| `inputs/<pack>.yaml` | The items to generate: `items: [{id, inputs: {...}}]` |
| `requests/<pack>-v<version>-<n>.json` | Rendered Message Batch requests. **Reviewed in a PR before anything is sent**; the workflow sends only files on `main` |
| `results/<batch>/` | Raw results and the cost summary, downloaded from the workflow run |
| `outputs/<pack>/<item>.json` | Each checked reply with its provenance (model, pack and version, fingerprint, batch, date, review state) |
| `ledger.json` | Per item: fingerprint and status (`pending`, `accepted`, `failed`, `retry`); per batch: cost |

## One round

1. **Render:** `python tool/claude_builder.py render content/builds/<slug> --pack <pack> --label "<label>"`. Items whose fingerprint already has an accepted output are skipped. It prints the worst case that will be reserved.
2. **PR:** commit the request file and the ledger, and merge after CI.
3. **Send.** Owner's yes needed; it spends credit. Run *Claude content builder (owner-approved)* with `action=submit` and the request file, then approve the environment.
4. **Collect:** run it again with `action=results` and the batch id once `status` says `ended`. The run keeps `results.jsonl` and `summary.json` as an artifact for 30 days.
5. **Import:**
   1. `gh run download <run> -n claude-batch-results -D content/builds/<slug>/results/<batch>`
   2. `python tool/claude_builder.py import content/builds/<slug> --results .../results.jsonl --summary .../summary.json`
6. **PR again.** Accepted outputs are still drafts: they need the checkers, a blind review and approval before any course uses them. Failed items are rendered again (or fixed with a later fix pack) in the next round.
