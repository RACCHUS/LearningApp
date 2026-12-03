-- pgTAP: Coverage Matrix source data (migration 20261122040000).
begin;
create extension if not exists pgtap with schema extensions;
set local search_path = public, extensions;
select plan(13);

insert into public.learning_targets (id, target_type, title, slug) values
  ('ce000000-0000-4000-8000-000000000010', 'curriculum_standard', 'Cov Book', 'test-cov-book');
insert into public.target_versions (id, target_id, version_code, status) values
  ('ce000000-0000-4000-8000-000000000011', 'ce000000-0000-4000-8000-000000000010', 'C1', 'draft');
insert into public.curriculum_nodes (id, target_version_id, node_type, title, code, sort_order) values
  ('ce000000-0000-4000-8000-000000000021', 'ce000000-0000-4000-8000-000000000011', 'objective', 'Covered', '1.1', 1),
  ('ce000000-0000-4000-8000-000000000022', 'ce000000-0000-4000-8000-000000000011', 'objective', 'Empty', '1.2', 2);
insert into public.lessons (id, title, visibility, origin_target_version_id, tags) values
  ('ce000000-0000-4000-8000-000000000101', 'Lesson', 'public', 'ce000000-0000-4000-8000-000000000011', array['unreviewed','test-cov-topic']);
insert into public.curriculum_node_lessons (curriculum_node_id, lesson_id, sort_order) values
  ('ce000000-0000-4000-8000-000000000021', 'ce000000-0000-4000-8000-000000000101', 1);
insert into public.lesson_blocks (lesson_id, block_type, sort_order, content) values
  ('ce000000-0000-4000-8000-000000000101', 'markdown', 1, '{"text":"Read this."}'),
  ('ce000000-0000-4000-8000-000000000101', 'markdown', 2, '{"text":"**Example 1: Find it**"}'),
  ('ce000000-0000-4000-8000-000000000101', 'markdown', 4, '{"text":"### Applied Problem: Break-even\n\nSo x = 240."}'),
  ('ce000000-0000-4000-8000-000000000101', 'markdown', 5, '{"text":"See the Applied Problem above."}'),
  ('ce000000-0000-4000-8000-000000000101', 'practice_prompt', 3, '{"prompt":"Try it"}');

select is(public.get_coverage_matrix('test-cov-book')->'objectives', '[]'::jsonb,
  'drafts are not counted');
update public.target_versions set status = 'review_ready' where id = 'ce000000-0000-4000-8000-000000000011';
update public.target_versions set status = 'published' where id = 'ce000000-0000-4000-8000-000000000011';

create temp table m as select public.get_coverage_matrix('test-cov-book')->'objectives' as v;
select is(jsonb_array_length((select v from m)), 2, 'one row per objective');
select is((select v->0->>'teach_blocks' from m), '4', 'reading blocks count as teach');
select is((select v->0->>'example_blocks' from m), '2',
  'imported worked examples, and problems worked under an Applied Problem heading, count as examples');
-- One rule (migration 20261208020000) for the matrix, rescue and version evidence.
select ok(private.is_example_block('example', '{}'), 'an example block is an example');
select ok(not private.is_example_block('callout', '{"text":"**Example**"}')
  and not private.is_example_block('markdown', '{}') and not private.is_example_block('markdown', null),
  'other blocks and empty text are not');
select is(private.version_evidence('ce000000-0000-4000-8000-000000000011')->>'example_blocks', '2',
  'version evidence counts the same blocks');
select ok(not has_function_privilege('authenticated', 'private.is_example_block(text, jsonb)', 'execute')
  and not has_function_privilege('anon', 'private.is_example_block(text, jsonb)', 'execute'),
  'the rule is not callable from the app');
select is((select v->0->>'unreviewed' from m), 'true', 'unreviewed content is flagged');
select is((select v->1->>'lessons' from m), '0', 'an objective with no lesson is a gap row');
-- Reuse-value priority (migration 20261123030000): missing roles / 4 times
-- fan-in (floors at 1) times the request boost (1 with no votes).
select is((select v->0->>'priority' from m), '0.250', 'only checks missing: priority 0.25');
select is((select v->1->>'priority' from m), '1.000', 'everything missing: priority 1');
select is((select v->0->>'fan_in' from m), '1', 'fan-in floors at one book');

select * from finish();
rollback;
