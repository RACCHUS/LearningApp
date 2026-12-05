-- ANA-205: the first comparison, written but not started.
--
-- Prealgebra 6.1 "Understand Percent" (R9, an open textbook section). The other
-- version is the same lesson with a short summary after its objectives. Every line
-- of the summary is taught in the lesson. An administrator starts it on the
-- Comparisons tab; until then the lesson opens as published for everyone.
--
-- 64 people in each group find a difference of half a standard deviation four
-- times out of five.
--
-- The lesson was imported into production and exists nowhere else, so elsewhere
-- this does nothing. It also does nothing if the lesson is no longer as reviewed.

DO $$
DECLARE
  v_lesson constant uuid := 'b23c4dde-2fa7-4c89-a67a-a1c35a9d81f5';
  v_questions uuid[] := ARRAY(SELECT i.id FROM public.assessment_items AS i
                               WHERE i.lesson_id = v_lesson ORDER BY i.id);
  v_blocks jsonb;
BEGIN
  SELECT pg_catalog.jsonb_agg(b.value ORDER BY b.place) INTO v_blocks
    FROM (SELECT b.sort_order::numeric AS place,
                 pg_catalog.jsonb_build_object('id', b.id) AS value
            FROM public.lesson_blocks AS b WHERE b.lesson_id = v_lesson
           UNION ALL
          SELECT 1.5, pg_catalog.jsonb_build_object(
            'block_type', 'callout',
            'content', pg_catalog.jsonb_build_object(
              'type', 'key_concept',
              'title', 'This section in short',
              'body', concat_ws(E'\n',
                '- A percent is a ratio whose denominator is $100$: $44\%$ is $\frac{44}{100}$.',
                '- **Percent to fraction:** write it over $100$, then simplify.',
                '- **Percent to decimal:** move the decimal point two places to the left and remove the $\%$ sign: $6\%$ is $0.06$, and $135\%$ is $1.35$.',
                '- **Decimal to percent:** move the decimal point two places to the right and add the $\%$ sign: $0.83$ is $83\%$.',
                '- **Fraction to percent:** change it to a decimal first: $\frac{3}{4}$ is $0.75$, which is $75\%$.',
                '',
                '*Summary added by LearningApp. It is not in the original section.*')))) AS b;

  IF cardinality(v_questions) <> 12 OR pg_catalog.jsonb_array_length(v_blocks) <> 60
     OR NOT EXISTS (SELECT 1 FROM public.lessons AS l
                     WHERE l.id = v_lesson AND l.visibility = 'public') THEN
    RAISE NOTICE 'The lesson of the first comparison is not here as reviewed: nothing was written';
    RETURN;
  END IF;

  PERFORM private.add_lesson_comparison(
    'percent-summary-first', v_lesson,
    'Does a short summary at the start help people answer more questions right?',
    'The other version adds a summary of five lines after the list of objectives. '
      'Everything else is the same.',
    v_blocks, v_questions, 14, 64,
    'AI review (Claude), 2026-12-04: each line checked against the section');
END;
$$;
