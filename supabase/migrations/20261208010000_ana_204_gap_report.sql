-- ANA-204: what learners look for and do not find.
--
--   get_product_analytics_gaps(p_days)  content gaps and search gaps
--
-- Nothing new is collected, and there is no typed word to read: a search event
-- holds where it was made and how many results there were, as fixed values.
-- Definitions: docs/analytics/ANA_204_GAP_REPORT.md.
--
-- Rules, as in ANA-108:
--   * An administrator only, checked on every call. Guests are refused.
--   * Figures about people cover those who opted in. Nothing recorded is
--     "not_measured", never zero.
--   * The split of searches is shown whole or not at all.
--   * Per goal, how many people chose it is shown from five up. Zero to four
--     read the same (null), so a goal one person chose looks like a goal nobody
--     chose.
--
-- get_coverage_fill_list is replaced so that the moderators' list, the coverage
-- matrix and this report agree. 20261124130000 changed what the matrix counts
-- (graded lesson questions are practice; a check is an independent one, and six
-- are needed) but not the list, which went on calling every objective without a
-- practice prompt a gap, and an objective with six independent checks unchecked.

-- What each objective of a published curriculum is missing, by the coverage
-- matrix's own counts and its own rule (see "deficit" there).
CREATE FUNCTION private.coverage_objective_gaps()
RETURNS TABLE (target_slug text, is_listed boolean, objective jsonb, missing text[])
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT t.slug, t.status = 'published' AND t.is_public, o.value,
         array_remove(ARRAY[
           CASE WHEN (o.value->>'teach_blocks')::bigint = 0 THEN 'teach' END,
           CASE WHEN (o.value->>'example_blocks')::bigint = 0 THEN 'example' END,
           CASE WHEN (o.value->>'practice_items')::bigint
                   + (o.value->>'graded_practice_items')::bigint = 0 THEN 'practice' END,
           CASE WHEN (o.value->>'held_out_items')::bigint < 6 THEN 'check' END], NULL)
    FROM public.learning_targets AS t
   CROSS JOIN LATERAL pg_catalog.jsonb_array_elements(
           public.get_coverage_matrix(t.slug)->'objectives') AS o(value)
   WHERE EXISTS (SELECT 1 FROM public.target_versions AS v
                  WHERE v.target_id = t.id AND v.status = 'published');
$$;
REVOKE ALL ON FUNCTION private.coverage_objective_gaps() FROM PUBLIC, anon, authenticated;

-- Same fields and order as before; only what counts as missing changes.
CREATE OR REPLACE FUNCTION public.get_coverage_fill_list(p_limit integer DEFAULT 100)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT private.is_moderator() THEN
    RAISE EXCEPTION 'Moderator authorization required' USING ERRCODE = '42501';
  END IF;

  RETURN coalesce((
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'target_slug', s.target_slug, 'objective_id', s.objective->'objective_id',
             'code', s.objective->'code', 'title', s.objective->'title',
             'missing', to_jsonb(s.missing),
             'tags', (SELECT coalesce(pg_catalog.jsonb_agg(tg.value ORDER BY tg.value), '[]'::jsonb)
                        FROM pg_catalog.jsonb_array_elements_text(s.objective->'tags') AS tg(value)
                       WHERE NOT private.is_generic_tag(tg.value)),
             'priority', s.objective->'priority', 'fan_in', s.objective->'fan_in',
             'gap_count', s.objective->'gap_count',
             'frequency_boost', round((1 + least(1.0,
                ln(1 + (s.objective->>'gap_count')::integer) / ln(101)))::numeric, 3),
             'coverage_deficit', round(cardinality(s.missing)::numeric / 4, 3),
             'work_units', 1)
           ORDER BY (s.objective->>'priority')::numeric DESC, s.target_slug, s.objective->>'code')
      FROM (SELECT g.target_slug, g.objective, g.missing
              FROM private.coverage_objective_gaps() AS g
             WHERE cardinality(g.missing) > 0
             ORDER BY (g.objective->>'priority')::numeric DESC, g.target_slug,
                      g.objective->>'code'
             LIMIT least(greatest(coalesce(p_limit, 100), 1), 500)) AS s
  ), '[]'::jsonb);
END;
$$;

-- Public published goals that cannot be studied and checked yet. A goal with at
-- least one objective belongs to the coverage matrix instead.
CREATE FUNCTION analytics.goals_without_curriculum()
RETURNS TABLE (target_id uuid, slug text, title text, has text)
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT t.id, t.slug, t.title,
         CASE WHEN bool_or(c.lesson_id IS NOT NULL) THEN 'lessons'
              WHEN bool_or(n.id IS NOT NULL) THEN 'outline'
              ELSE 'nothing' END
    FROM public.learning_targets AS t
    JOIN public.target_versions AS v ON v.target_id = t.id AND v.status = 'published'
    LEFT JOIN public.curriculum_nodes AS n ON n.target_version_id = v.id
    LEFT JOIN public.curriculum_node_lessons AS c ON c.curriculum_node_id = n.id
   WHERE t.status = 'published' AND t.is_public
   GROUP BY t.id, t.slug, t.title
  HAVING NOT coalesce(bool_or(n.node_type = 'objective'), false);
$$;
REVOKE ALL ON FUNCTION analytics.goals_without_curriculum()
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.get_product_analytics_gaps(p_days integer DEFAULT 7)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_asof timestamptz := now();
  v_since timestamptz;
  v_content jsonb;
  v_opted_in bigint;
  v_searches bigint;
  v_searchers bigint;
  v_search_status text;
  v_goals jsonb;
  v_objectives jsonb;
  v_places jsonb;
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false)
     OR NOT EXISTS (
       SELECT 1 FROM auth.users u WHERE u.id = v_user AND u.is_anonymous IS FALSE
     ) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF p_days IS NULL OR p_days NOT IN (1, 7, 30) THEN
    RAISE EXCEPTION 'Unsupported analytics window' USING ERRCODE = '22023';
  END IF;
  v_since := v_asof - make_interval(days => p_days);
  v_content := analytics.content_coverage();

  SELECT count(*) INTO v_opted_in
    FROM analytics.product_consents AS c WHERE c.consented;

  WITH chosen AS (
    SELECT x.root_id, count(DISTINCT x.user_id) AS people
      FROM public.learning_contexts AS x
      JOIN analytics.product_consents AS c ON c.user_id = x.user_id AND c.consented
     WHERE x.root_type = 'target' AND x.created_at >= v_since
     GROUP BY x.root_id
    HAVING count(DISTINCT x.user_id) >= 5
  )
  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'slug', g.slug, 'title', g.title, 'has', g.has, 'people', ch.people)
         ORDER BY ch.people DESC NULLS LAST,
                  array_position(ARRAY['nothing', 'outline', 'lessons'], g.has),
                  g.title), '[]'::jsonb)
    INTO v_goals
    FROM analytics.goals_without_curriculum() AS g
    LEFT JOIN chosen AS ch ON ch.root_id = g.target_id::text;

  SELECT pg_catalog.jsonb_build_object(
           'total', count(*),
           'incomplete', count(*) FILTER (WHERE cardinality(g.missing) > 0),
           'missing', pg_catalog.jsonb_build_object(
             'teach', count(*) FILTER (WHERE 'teach' = ANY (g.missing)),
             'example', count(*) FILTER (WHERE 'example' = ANY (g.missing)),
             'practice', count(*) FILTER (WHERE 'practice' = ANY (g.missing)),
             'check', count(*) FILTER (WHERE 'check' = ANY (g.missing))))
    INTO v_objectives
    FROM private.coverage_objective_gaps() AS g
   WHERE g.is_listed;

  SELECT count(*), count(DISTINCT e.user_id) INTO v_searches, v_searchers
    FROM analytics.product_events AS e
   WHERE e.received_at >= v_since AND e.event_name = 'resource_search_submitted';
  v_search_status := CASE WHEN v_searches = 0 THEN 'not_measured'
                          WHEN v_searchers < 5 THEN 'small_cohort_suppressed'
                          ELSE 'measured' END;

  IF v_search_status = 'measured' THEN
    WITH ev AS (
      SELECT e.user_id, e.properties->>'source_type' AS place,
             e.properties->>'result_band' AS band
        FROM analytics.product_events AS e
       WHERE e.received_at >= v_since
         AND e.event_name = 'resource_search_submitted'
    ), cells AS (
      SELECT count(DISTINCT ev.user_id) AS people
        FROM ev GROUP BY ev.place, ev.band
    ), places AS (
      SELECT p.place, p.ord, count(DISTINCT ev.user_id) AS people,
             count(ev.user_id) AS n,
             count(DISTINCT ev.user_id) FILTER (WHERE ev.band = 'none') AS none_people,
             count(ev.user_id) FILTER (WHERE ev.band = 'none') AS none_n
        FROM pg_catalog.unnest(ARRAY['library', 'library_goal'])
               WITH ORDINALITY AS p(place, ord)
        LEFT JOIN ev ON ev.place = p.place
       GROUP BY p.place, p.ord
    )
    SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'place', p.place,
             'searches', analytics.small_group_count(p.people, p.n),
             'found_nothing', analytics.small_group_count(p.none_people, p.none_n),
             'share', CASE WHEN p.people >= 20
                           THEN round(p.none_n::numeric / p.n, 3) END)
           ORDER BY p.ord)
      INTO v_places
      FROM places AS p
     WHERE NOT EXISTS (SELECT 1 FROM cells AS c WHERE c.people < 5);
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'window_days', p_days, 'as_of', v_asof, 'window_start', v_since,
    'min_people', 5, 'min_people_for_share', 20,
    'goals', pg_catalog.jsonb_build_object(
      'public', v_content->'goals',
      'choice_status', CASE WHEN v_opted_in = 0 THEN 'not_measured'
                            WHEN v_opted_in < 5 THEN 'small_cohort_suppressed'
                            ELSE 'measured' END,
      'without_curriculum', v_goals),
    'objectives', v_objectives,
    'requests', (
      SELECT pg_catalog.jsonb_build_object(
               'open', count(*) FILTER (WHERE w.status = 'open'),
               'to_review', count(*) FILTER (WHERE w.status = 'proposed'))
        FROM public.content_wanted_needs AS w),
    'searches', pg_catalog.jsonb_build_object(
      'status', v_search_status, 'places', v_places),
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'What people searched for',
        'reason', 'The words are never recorded, so a search that found nothing cannot name the missing topic. Requests can.'),
      pg_catalog.jsonb_build_object('measure', 'Official pages we list but do not teach',
        'reason', 'The directory of official pages is not linked to our goals yet.')));
END;
$$;
REVOKE ALL ON FUNCTION public.get_product_analytics_gaps(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_gaps(integer)
  TO authenticated, service_role;
