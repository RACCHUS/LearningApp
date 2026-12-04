#!/usr/bin/env python3
"""ANA-401: the analytics under far more use than there is, LOCAL database only.

Copies the local database inside its own container, fills the copy with made-up
people who opted in, their events, first answers and study time, then measures:

  * sending: many devices calling record_product_events at once (pgbench);
  * reading: every administrator report, the daily checks and the clean-up;
  * size: bytes for each event, and what that means for a 500 MB database.

    python tool/analytics_load_test.py --container supabase_db_LearningApp \
        --people 10000 --events 1000000

The copy is dropped at the end (--keep keeps it). The original is only read.
It talks to a Docker container by name, so it cannot reach production.
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
import time

DB = "ana_load"
OBJECTIVES, CHECKS = 100, 8
# The browser roles' statement_timeout: a report slower than this never arrives.
LIMIT_MS = 8000

SEED = """
SET session_replication_role = replica;
SET synchronous_commit = off;
TRUNCATE analytics.product_events, analytics.product_consents, analytics.product_daily_rollup;
UPDATE analytics.product_release_gate SET approved_policy_version = 'load', policy_approved_at = now(),
  reviewed_by = 'load-test', collection_enabled = true WHERE id = 1;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'analytics.product_events';
CREATE FUNCTION public.load_person(n bigint) RETURNS uuid LANGUAGE sql IMMUTABLE AS
$$ SELECT ('a4010000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data, created_at)
SELECT public.load_person(n), 'load-' || n || '@example.invalid', false,
       '{"product_analytics_eligible":true}', now() - interval '100 days' FROM generate_series(0, :people) n;
INSERT INTO public.users (id, email)
SELECT public.load_person(n), 'load-' || n || '@example.invalid' FROM generate_series(0, :people) n
ON CONFLICT DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role) VALUES (public.load_person(0), 'admin');
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
SELECT public.load_person(n), true, now() - interval '95 days', 'load' FROM generate_series(1, :people) n;

-- A goal with objectives, lessons and independent checks.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public)
VALUES ('a4010000-0000-4000-9000-000000000001', 'certification', 'Load goal', 'load-goal', 'published', true);
INSERT INTO public.target_versions (id, target_id, version_code, status)
VALUES ('a4010000-0000-4000-9000-000000000002', 'a4010000-0000-4000-9000-000000000001', 'v1', 'draft');
INSERT INTO public.knowledge_concepts (id, slug, name)
SELECT ('a4010000-0000-4000-9001-' || lpad(n::text, 12, '0'))::uuid, 'load-' || n, 'Load ' || n
  FROM generate_series(1, :objectives) n;
INSERT INTO public.curriculum_nodes (id, target_version_id, title, code, node_type)
SELECT ('a4010000-0000-4000-9002-' || lpad(n::text, 12, '0'))::uuid, 'a4010000-0000-4000-9000-000000000002',
       'Objective ' || n, n::text, 'objective' FROM generate_series(1, :objectives) n;
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id)
SELECT ('a4010000-0000-4000-9002-' || lpad(n::text, 12, '0'))::uuid,
       ('a4010000-0000-4000-9001-' || lpad(n::text, 12, '0'))::uuid FROM generate_series(1, :objectives) n;
INSERT INTO public.lessons (id, title, user_id, visibility)
SELECT ('a4010000-0000-4000-9003-' || lpad(n::text, 12, '0'))::uuid, 'Load lesson ' || n,
       public.load_person(0), 'public' FROM generate_series(1, :objectives) n;
INSERT INTO public.curriculum_node_lessons (curriculum_node_id, lesson_id)
SELECT ('a4010000-0000-4000-9002-' || lpad(n::text, 12, '0'))::uuid,
       ('a4010000-0000-4000-9003-' || lpad(n::text, 12, '0'))::uuid FROM generate_series(1, :objectives) n;
SET session_replication_role = origin;
SELECT public.ingest_held_out_items('a4010000-0000-4000-9000-000000000002', jsonb_agg(jsonb_build_object(
    'key', 'load-' || o || '-' || c, 'interaction_type', 'numeric_entry',
    'prompt', 'Evaluate ' || o || ' + ' || c || ' (load)',
    'scoring_spec', jsonb_build_object('correct_value', o + c, 'tolerance', 0),
    'explanation', 'Add.', 'concept_slugs', jsonb_build_array('load-' || o),
    'review', jsonb_build_object('author_ref', 'load', 'ai_drafted', true, 'reviewer_kind', 'ai',
      'reviewer_model', 'fictional-model', 'reviewer_ref', 'ai-review:load',
      'reviewer_qualification', 'none', 'reviewed_on', '2026-12-01',
      'review_status', 'approved', 'rights_review_status', 'approved'))) ) IS NOT NULL AS items
  FROM generate_series(1, :objectives) o, generate_series(1, :checks) c GROUP BY o / 10;
UPDATE public.assessment_items SET difficulty = 'beginner', cognitive_level = 'recall'
 WHERE prompt LIKE '%(load)';
UPDATE public.target_versions SET status = 'review_ready' WHERE id = 'a4010000-0000-4000-9000-000000000002';
UPDATE public.target_versions SET status = 'published' WHERE id = 'a4010000-0000-4000-9000-000000000002';
SET session_replication_role = replica;

-- Ninety-one days of events, so that the clean-up has a day to delete. Few people do most of it, as everywhere.
INSERT INTO analytics.product_events (user_id, event_id, session_id, event_name,
  occurred_at_client, received_at, properties, payload_sha256)
SELECT public.load_person(1 + floor(:people * power(x.r, 2))::bigint), gen_random_uuid(),
       md5(floor(:people * power(x.r, 2))::text || (x.at::date)::text)::uuid, k.name,
       x.at, x.at + CASE WHEN x.r2 < 0.05 THEN interval '3 hours' ELSE interval '5 seconds' END,
       k.props, md5(x.i::text) || md5(x.r::text)
  FROM (SELECT i, random() AS r, random() AS r2, 1 + floor(random() * 10)::int AS kind,
               now() - random() * interval '91 days' AS at
          FROM generate_series(1, :events) i) x
  JOIN (VALUES
    (1, 'app_session_started', '{"surface":"learn"}'::jsonb),
    (2, 'surface_viewed', '{"surface":"learn"}'), (3, 'surface_viewed', '{"surface":"library"}'),
    (4, 'surface_viewed', '{"surface":"progress"}'),
    (5, 'lesson_engaged', '{"resource_id":"a4010000-0000-4000-9003-000000000001","mode":"open"}'),
    (6, 'lesson_engaged', '{"resource_id":"a4010000-0000-4000-9003-000000000002","mode":"open"}'),
    (7, 'resource_search_submitted', '{"source_type":"library","result_band":"few"}'),
    (8, 'external_resource_shown', '{"resource_id":"load:a","provider_category":"issuer"}'),
    (9, 'external_resource_clicked', '{"resource_id":"load:a","provider_category":"issuer"}'),
    (10, 'feature_error_observed', '{"error_category":"offline","feature":"lesson"}')
  ) AS k(kind, name, props) ON k.kind = x.kind
 ORDER BY x.at;  -- as they would have arrived

-- Three studied lessons for each person, with answers before and after.
INSERT INTO public.learner_activity_progress
  (user_id, content_kind, content_id, version_key, reporting_date_utc, completed, active_seconds, updated_at)
SELECT public.load_person(p.n), 'legacy_lesson',
       'a4010000-0000-4000-9003-' || lpad((1 + (p.n * 7 + l.k * 13) % :objectives)::text, 12, '0'), 'v1',
       (now() - (p.n % 85 + 2) * interval '1 day')::date, true, 600, now() - (p.n % 85 + 2) * interval '1 day'
  FROM generate_series(1, :people) AS p(n), generate_series(0, 2) AS l(k) ON CONFLICT DO NOTHING;
INSERT INTO private.learner_progress_events
  (user_id, idempotency_key, payload_sha256, event_type, content_kind, content_id, version_key,
   occurred_at, reporting_date_utc, received_at)
SELECT a.user_id, 'load-' || a.content_id, repeat('0', 64), 'lesson_completed', a.content_kind, a.content_id,
       a.version_key, a.updated_at, a.reporting_date_utc, a.updated_at FROM public.learner_activity_progress a
 WHERE a.user_id >= public.load_person(1) AND a.version_key = 'v1';
INSERT INTO public.learning_contexts (user_id, label, root_type, root_id, created_at)
SELECT public.load_person(n), 'Load', 'target', 'a4010000-0000-4000-9000-000000000001', now() - (n % 85 + 5) * interval '1 day'
  FROM generate_series(1, :people) n;
INSERT INTO private.item_response_log (item_id, user_id, score, responded_at)
SELECT i.id, a.user_id, (random() < 0.4 + 0.2 * (i.k > 4)::int)::int,
       a.updated_at + CASE WHEN i.k <= 4 THEN interval '-1 day' ELSE interval '1 day' END
  FROM public.learner_activity_progress a
  JOIN (SELECT ai.id, aic.concept_id, row_number() OVER (PARTITION BY aic.concept_id ORDER BY ai.id) AS k
          FROM public.assessment_items ai JOIN public.assessment_item_concepts aic ON aic.assessment_item_id = ai.id
         WHERE ai.prompt LIKE '%(load)') i
    ON right(i.concept_id::text, 12) = right(a.content_id, 12)
 WHERE a.version_key = 'v1' ON CONFLICT DO NOTHING;
SET session_replication_role = origin;
VACUUM ANALYZE;
"""

SEND = r"""
\set n random(1, :people)
BEGIN;
SELECT set_config('request.jwt.claim.sub', public.load_person(:n)::text, true);
SET LOCAL ROLE authenticated;
SELECT public.record_product_events(ARRAY(SELECT jsonb_build_object(
  'event_id', gen_random_uuid(), 'session_id', gen_random_uuid(), 'event_name', 'surface_viewed',
  'schema_version', 1, 'occurred_at_client', now(), 'properties', '{"surface":"learn"}'::jsonb)
  FROM generate_series(1, 3)));
COMMIT;
"""

REPORTS = [
    ("Overview", "public.get_product_analytics_overview(30)"),
    ("Daily totals", "public.get_product_analytics_daily(90)"),
    ("Usage & discovery", "public.get_product_analytics_usage(30)"),
    ("Learning & content", "public.get_product_analytics_learning(30)"),
    ("Gaps", "public.get_product_analytics_gaps(30)"),
    ("First steps", "public.get_product_analytics_first_steps(30)"),
    ("Operations", "public.get_product_analytics_operations(30)"),
]


class Db:
    def __init__(self, container: str):
        self.container = container

    def sh(self, script: str, stdin: str | None = None) -> str:
        r = subprocess.run(
            ["docker", "exec", "-i", "-e", "PGHOST=127.0.0.1", "-e", "PGPASSWORD=postgres",
             self.container, "bash", "-c", script],
            input=stdin, capture_output=True, text=True, encoding="utf-8")
        if r.returncode:
            sys.exit(f"Failed: {script[:100]}\n{r.stdout[-1500:]}\n{r.stderr[-1500:]}")
        return r.stdout

    def sql(self, text: str, user: str = "postgres", **variables) -> str:
        flags = " ".join(f"-v {k}={v}" for k, v in variables.items())
        return self.sh(f"psql -U {user} -d {DB} -AtXq -v ON_ERROR_STOP=1 {flags}", text)

    def timed(self, call: str, role: str | None, repeat: int) -> list[float]:
        """Milliseconds for each run, as the administrator or the scheduler."""
        become = "" if role is None else (
            "SELECT set_config('request.jwt.claim.sub', public.load_person(0)::text, false) \\g /dev/null\n"
            f"SET ROLE {role};\nSET statement_timeout = 0;\n")
        out = self.sql(become + "\\timing on\n" + f"SELECT {call} \\g /dev/null\n" * repeat)
        return [float(m) for m in re.findall(r"Time: ([\d.]+) ms", out)]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--container", required=True)
    ap.add_argument("--people", type=int, default=10_000)
    ap.add_argument("--events", type=int, default=1_000_000)
    ap.add_argument("--clients", type=int, default=20)
    ap.add_argument("--seconds", type=int, default=20)
    ap.add_argument("--keep", action="store_true")
    a = ap.parse_args()
    if not a.container.startswith("supabase_db_"):
        sys.exit("Refusing: not a local Supabase database container.")
    db = Db(a.container)
    admin = "psql -U supabase_admin -d postgres -qAtX"
    db.sh(f'{admin} -c "DROP DATABASE IF EXISTS {DB} WITH (FORCE)" -c "CREATE DATABASE {DB}"')
    try:
        # Some extension objects cannot be restored twice; the checks below fail if it matters.
        db.sh(f"pg_dump -U supabase_admin -Fc postgres | pg_restore -U supabase_admin -d {DB} 2>/dev/null || true")
        db.sh(f'{admin} -c "ALTER DATABASE {DB} OWNER TO postgres"')
        t0 = time.time()
        db.sql(SEED, user="supabase_admin", people=a.people, events=a.events,
               objectives=OBJECTIVES, checks=CHECKS)
        print(f"{a.people:,} people, {a.events:,} events in 90 days "
              f"(filled in {time.time() - t0:.0f} s)\n")

        size, rows = (int(x) for x in db.sql(
            "SELECT pg_total_relation_size('analytics.product_events') || '|' || count(*) "
            "FROM analytics.product_events").split("|"))
        answers = db.sql("SELECT count(*) || ' first answers, ' || "
                         "pg_size_pretty(pg_total_relation_size('private.item_response_log')) "
                         "FROM private.item_response_log").strip()
        print(f"Size: {size / rows:.0f} bytes for each event with its indexes, "
              f"{size / 1e6:.0f} MB in all; {answers}\n")

        db.sh("cat > /tmp/ana_send.sql", SEND)
        out = db.sh(f"pgbench -n -U postgres -c {a.clients} -j 4 -T {a.seconds} -D people={a.people} "
                    f"-f /tmp/ana_send.sql --failures-detailed -r {DB} 2>&1; rm /tmp/ana_send.sql")
        tps = float(re.search(r"tps = ([\d.]+)", out)[1])
        latency = float(re.search(r"latency average = ([\d.]+)", out)[1])
        print(f"Sending, {a.clients} devices at once, 3 events each: {tps:.0f} calls/s "
              f"({tps * 3:.0f} events/s), {latency:.1f} ms on average")
        if "aborted" in out:
            print("  " + next(line for line in out.splitlines() if "aborted" in line))
        print()

        print("| What | First | Then | Limit |\n|---|---|---|---|")
        slow = []
        jobs = [(n, c, "authenticated", LIMIT_MS) for n, c in REPORTS]
        jobs += [("Daily checks", "analytics.run_daily_checks()", None, None),
                 ("90-day clean-up", "analytics.run_retention()", None, None)]
        for name, call, role, limit in jobs:
            ms = db.timed(call, role, 3)
            if limit and max(ms) > limit / 2:
                slow.append(name)
            print(f"| {name} | {ms[0]:,.0f} ms | {min(ms[1:]):,.0f} ms | "
                  f"{f'{limit:,} ms' if limit else 'none'} |")
        found = db.sql("SELECT string_agg(check_key || ' ' || problems, ', ') FROM analytics.daily_checks "
                       "WHERE problems > 0").strip()
        print(f"\nDaily checks on this data found: {found or 'nothing'}")
        if slow:
            print(f"Over half the limit: {', '.join(slow)}")
    finally:
        if not a.keep:
            db.sh(f'{admin} -c "DROP DATABASE IF EXISTS {DB} WITH (FORCE)"')


if __name__ == "__main__":
    main()
