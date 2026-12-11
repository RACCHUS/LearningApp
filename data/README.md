# Data and source manifests

This directory contains reviewed source data and fixtures. It is **not** the canonical curriculum directory and files here are not automatically published to Supabase.

## Layout

- `catalog/` — source-backed catalog inputs and staged issuer/pathway manifests (for example Florida licensing and issuer-verified pilot data). Follow each manifest's review/provenance requirements.
- `pay/` — the reviewed BLS pay file (OEWS national median annual wage per SOC code, GJ-4), pinned by SHA-256 in `tool/catalog_bls_pay.py` and imported by its owner-approved workflow.
- `taxonomy/` — taxonomy source registry and source-access/rights review metadata.
- `samples/` — lesson fixtures used by import/integration tests.
- `source_texts/` — verbatim copies of public-domain source texts that a manifest is checked against, with retrieval URL, date and sha256 (for example `uscis-civics-2025-m1778.json`, the official 128 civics questions and answers, used by `tool/tests/test_uscis_civics_manifest.py`).
- `source_tocs/` — tables of contents of cited open textbooks, with provenance, so tests can check that section citations name real sections (for example `openstax-psychology-1e.json`, used by `tool/tests/test_clep_psychology_citations.py`).
- `content/` (repository root) — versioned curriculum manifests validated and ingested by the curriculum pipeline.
- `assets/lessons/` (repository root) — bundled lesson content used by the app's lesson provider.

## Validation and ingestion

- Validate catalog manifests with the matching `tool/catalog_*.py validate` command.
- Validate curriculum manifests with `dart run tool/lint_manifest.dart --dir content/`.
- Use the documented guarded or service-role ingestion workflow only when explicitly authorized.

Do not treat staged candidates as official, reviewed, or published merely because they exist in this repository. Source provenance, rights, review status, and effective dates remain required.
