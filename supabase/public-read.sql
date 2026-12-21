-- Jaguars Hub: let anyone read team data and media, without signing in.
-- The Playbook, Inbox and player accounts stay private, and only the coach can change anything.
-- Paste this into Supabase > SQL Editor and click Run. Safe to run more than once.

-- 1. Team data (schedule, roster, games, stats, gallery, news, orders, registrations, ...)
drop policy if exists "Anyone can read team data" on public.hub_docs;
create policy "Anyone can read team data"
  on public.hub_docs for select
  to anon, authenticated
  using (true);

-- 2. Photos and videos, except the Playbook's files (stored under playbook/)
drop policy if exists "Anyone can read team media" on storage.objects;
create policy "Anyone can read team media"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'hub-media' and name not like 'playbook/%');

-- Nothing here touches hub_playbook, the inbox tables or any write rules.
-- To undo:
--   drop policy "Anyone can read team data" on public.hub_docs;
--   drop policy "Anyone can read team media" on storage.objects;
