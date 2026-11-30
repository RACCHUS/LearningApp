-- Companion to external resources (companion plan v1.0 §3.3, "Nominated
-- resource"): a learner may suggest one of their own outside resources for
-- the catalog.
--
-- * New gate `content.resource_nominations`, default OFF, not release-ready.
--   Sending a suggestion checks it, and `content.learner_resources`, on the
--   server. Reading your own suggestions, withdrawing one and the moderator
--   queue never depend on it, so switching it off strands nothing.
-- * A suggestion is a copy of four fields of the learner's OWN resource row
--   (name, kind, https link, cost), taken on the server from that row. It
--   never includes what the learner ticked, their outline or anything marked
--   studied. It needs a link, a goal that is public, and a full account.
-- * Nothing is published by any of this. A moderator marks a suggestion
--   accepted or declined; "accepted" only means a maintainer intends to
--   write and review a catalog record in data/external_resources/. The
--   catalog is still built from those reviewed files alone.
-- * The moderator queue shows the suggestion and how many learners sent the
--   same link for the goal. It never shows who sent it.
-- * Owner-only reads (plus moderators), no direct writes from browsers,
--   removed with the account. Additive only.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('content.resource_nominations', 'Outside resource suggestions', 'Content', 'release', false, 'experimental', false,
  'A learner may send the name and link of one of their own outside resources to the maintainers as a suggestion for the catalog; moderators accept or decline, and nothing is published automatically')
ON CONFLICT (feature_key) DO NOTHING;

create table if not exists public.external_resource_nominations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  target_id uuid not null references public.learning_targets(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  kind text not null
    check (kind in ('video', 'video_series', 'course', 'book', 'article', 'podcast', 'class', 'other')),
  url text not null check (char_length(url) <= 2000 and url ~ '^https://[^\s/?#@]+([/?#]\S*)?$'),
  access text check (access is null or access in ('free_no_login', 'free_with_login', 'paid')),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  review_note text check (review_note is null or char_length(review_note) <= 1000),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, target_id, url)
);

create index if not exists external_resource_nominations_queue
  on public.external_resource_nominations (status, created_at);

alter table public.external_resource_nominations enable row level security;

create policy external_resource_nominations_select on public.external_resource_nominations
  for select to authenticated
  using (user_id = (select auth.uid()) or private.is_moderator());

revoke all on table public.external_resource_nominations from public, anon;
revoke insert, update, delete, truncate, references, trigger
  on table public.external_resource_nominations from authenticated;
grant select on table public.external_resource_nominations to authenticated;

-- Suggest one of the caller's own resources. Returns the suggestion's id
-- (the existing one if this link was already suggested for this goal).
create or replace function public.nominate_learner_resource(p_resource_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  c_max_pending constant integer := 5;
  v_uid uuid := (select auth.uid());
  v_row public.learner_external_resources%rowtype;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  if not private.site_feature_enabled('content.resource_nominations')
     or not private.site_feature_enabled('content.learner_resources') then
    raise exception 'feature_disabled' using errcode = '42501';
  end if;
  -- A guest session is still "authenticated"; suggestions need an account.
  if coalesce((select u.is_anonymous from auth.users u where u.id = v_uid), true) then
    raise exception 'account_required' using errcode = '42501';
  end if;

  select * into v_row
    from public.learner_external_resources r
   where r.id = p_resource_id and r.user_id = v_uid;
  if not found then
    raise exception 'resource_not_found' using errcode = 'P0002';
  end if;
  if v_row.url is null then
    raise exception 'link_required' using errcode = 'P0001';
  end if;
  -- The catalog is for goals everyone can see.
  if not exists (
    select 1 from public.learning_targets lt
     where lt.id = v_row.target_id
       and lt.status = 'published' and lt.is_public
       and (lt.is_official or lt.review_status = 'approved')
  ) then
    raise exception 'goal_not_public' using errcode = 'P0001';
  end if;

  select n.id into v_id
    from public.external_resource_nominations n
   where n.user_id = v_uid and n.target_id = v_row.target_id and n.url = v_row.url;
  if v_id is not null then
    return v_id;
  end if;
  if (select count(*) from public.external_resource_nominations n
       where n.user_id = v_uid and n.status = 'pending') >= c_max_pending then
    raise exception 'nomination_limit' using errcode = 'P0001';
  end if;

  insert into public.external_resource_nominations (user_id, target_id, title, kind, url, access)
  values (v_uid, v_row.target_id, v_row.title, v_row.kind, v_row.url, v_row.access)
  returning id into v_id;
  return v_id;
end;
$$;

-- Withdrawing your own suggestion never depends on the gate.
create or replace function public.withdraw_resource_nomination(p_nomination_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_found boolean;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '42501';
  end if;
  delete from public.external_resource_nominations n
   where n.id = p_nomination_id and n.user_id = v_uid;
  v_found := found;
  return v_found;
end;
$$;

-- The moderator queue. No learner id is returned.
create or replace function public.list_resource_nominations(p_status text default 'pending')
returns table (
  id uuid,
  target_id uuid,
  target_title text,
  title text,
  kind text,
  url text,
  access text,
  status text,
  review_note text,
  created_at timestamptz,
  same_link_count integer
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.is_moderator() then
    raise exception 'Moderators only' using errcode = '42501';
  end if;
  return query
    select n.id, n.target_id, lt.title, n.title, n.kind, n.url, n.access, n.status, n.review_note, n.created_at,
           (select count(distinct x.user_id)::integer
              from public.external_resource_nominations x
             where x.target_id = n.target_id and x.url = n.url)
      from public.external_resource_nominations n
      join public.learning_targets lt on lt.id = n.target_id
     where n.status = coalesce(p_status, 'pending')
     order by n.created_at
     limit 200;
end;
$$;

-- Accept or decline a pending suggestion. Publishes nothing.
create or replace function public.review_resource_nomination(
  p_nomination_id uuid,
  p_accept boolean,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if not private.is_moderator() then
    raise exception 'Moderators only' using errcode = '42501';
  end if;
  if p_accept is null then
    raise exception 'decision_required' using errcode = '22023';
  end if;
  update public.external_resource_nominations n
     set status = case when p_accept then 'accepted' else 'declined' end,
         review_note = nullif(btrim(p_note), ''),
         reviewed_by = v_uid,
         reviewed_at = now()
   where n.id = p_nomination_id and n.status = 'pending';
  if not found then
    raise exception 'not_pending' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.nominate_learner_resource(uuid) from public, anon;
revoke all on function public.withdraw_resource_nomination(uuid) from public, anon;
revoke all on function public.list_resource_nominations(text) from public, anon;
revoke all on function public.review_resource_nomination(uuid, boolean, text) from public, anon;
grant execute on function public.nominate_learner_resource(uuid) to authenticated;
grant execute on function public.withdraw_resource_nomination(uuid) to authenticated;
grant execute on function public.list_resource_nominations(text) to authenticated;
grant execute on function public.review_resource_nomination(uuid, boolean, text) to authenticated;
