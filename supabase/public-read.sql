-- Jaguars Hub: let anyone read the public team pages and media, without signing in.
-- Orders, registrations, birth dates, the Playbook, Inbox and player accounts stay private,
-- and only the coach can change anything.
-- Paste this into Supabase > SQL Editor and click Run. Safe to run more than once.
-- The coach's own read rule on hub_docs must already exist. To see the rules:
--   select policyname, cmd, roles, qual from pg_policies where tablename = 'hub_docs';

-- 1. Team data: only the collections listed here are public. Anything new stays private until it is added.
--    A player record that still holds a birth date (from version 3.12 or older) is held back until the
--    coach's app has moved the date to playerprivate/.
begin;
drop policy if exists "Anyone can read team data" on public.hub_docs;
create policy "Anyone can read team data"
  on public.hub_docs for select
  to anon, authenticated
  using (
    split_part(path, '/', 1) in ('schedule', 'reminders', 'games', 'hsstats',
      'gallery', 'videos', 'highlights', 'news', 'announcements', 'teams')
    or (split_part(path, '/', 1) = 'players' and coalesce(data->>'dob', '') = '')
  );
commit;

-- 2. Photos and videos, except the Playbook's files (stored under playbook/)
drop policy if exists "Anyone can read team media" on storage.objects;
create policy "Anyone can read team media"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'hub-media' and name not like 'playbook/%');

-- Nothing here touches hub_playbook, the inbox tables or any write rules.
-- To close visitor access, narrow the list above instead of dropping the rule: when nothing at all is
-- shared, versions 3.11 and 3.12 keep showing the copy already saved on the device.
