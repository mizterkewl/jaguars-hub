-- Jaguars Hub: account deletion and message reports, both needed for the App Store.
-- Paste this into Supabase > SQL Editor and click Run. Safe to run more than once. It deletes nothing by itself.
begin;

-- 1. A signed-in player (or someone waiting for approval) deletes their own account.
create or replace function public.hub_delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  coach text;
  r record;
begin
  if me is null then raise exception 'Not signed in.'; end if;
  if public.my_role()::text = 'coach' then raise exception 'The coach account can''t be deleted in the app.'; end if;

  select p.id::text into coach from public.hub_people p where p.role::text = 'coach' limit 1;
  delete from public.hub_reports where reporter_id::text = me::text
    or message_id::text in (select m.id::text from public.hub_messages m where m.sender_id::text = me::text);
  delete from public.hub_messages where sender_id::text = me::text;
  delete from public.hub_members where user_id::text = me::text;
  if coach is not null then
    execute format('update public.hub_threads set created_by = %L where created_by::text = %L', coach, me::text);
  end if;
  delete from public.hub_people where id::text = me::text;

  -- Any other team table that points at the sign-in (such as the approval record)
  for r in
    select c.conrelid::regclass as tbl, a.attname as col
    from pg_catalog.pg_constraint c
    join pg_catalog.pg_attribute a on a.attrelid = c.conrelid and a.attnum = c.conkey[1]
    where c.contype = 'f' and c.confrelid = 'auth.users'::regclass
      and c.connamespace = 'public'::regnamespace
      and c.conrelid <> 'public.hub_threads'::regclass
      and c.confdeltype in ('a', 'r')
      and a.attname in ('id', 'user_id', 'uid', 'player_id')
  loop
    execute format('delete from %s where %I::text = %L', r.tbl, r.col, me::text);
  end loop;

  delete from auth.users where id = me;
end $$;

-- 2. The coach sees reported messages and clears them.
create or replace function public.coach_reports() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if public.my_role()::text is distinct from 'coach' then raise exception 'Coach only.'; end if;
  return coalesce((
    select jsonb_agg(x.j order by x.j->>'created_at' desc) from (
      select distinct on (m.id) jsonb_build_object(
        'message_id', m.id, 'body', m.body, 'reason', rp.reason,
        'sender', coalesce(s.name, 'Former member'), 'reporter', coalesce(w.name, 'Former member'),
        'created_at', coalesce(to_jsonb(rp)->>'created_at', to_jsonb(m)->>'created_at')) as j
      from public.hub_reports rp
      join public.hub_messages m on m.id::text = rp.message_id::text
      left join public.hub_people s on s.id::text = m.sender_id::text
      left join public.hub_people w on w.id::text = rp.reporter_id::text
      where not coalesce(m.deleted, false)
      order by m.id
    ) x), '[]'::jsonb);
end $$;

create or replace function public.coach_clear_report(p_message text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if public.my_role()::text is distinct from 'coach' then raise exception 'Coach only.'; end if;
  delete from public.hub_reports where message_id::text = p_message;
end $$;

-- 3. Signed-in people only
revoke all on function public.hub_delete_my_account(), public.coach_reports(), public.coach_clear_report(text) from public, anon;
grant execute on function public.hub_delete_my_account(), public.coach_reports(), public.coach_clear_report(text) to authenticated;
commit;
