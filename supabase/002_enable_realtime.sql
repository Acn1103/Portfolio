-- ════════════════════════════════════════════════════════════════════
-- 002 — Enable Realtime for the content tables
--
-- Visitors' pages subscribe to database changes on these tables, so open
-- pages update automatically whenever the admin saves. Since 001 restricts
-- writes to the admin, only real admin changes can trigger an update.
-- Reads still go through RLS ("public read"), so nothing new is exposed.
--
-- HOW TO RUN: Supabase → SQL Editor → New query → paste → Run.
-- Safe to re-run.
-- ════════════════════════════════════════════════════════════════════

do $$
declare t text;
begin
  foreach t in array array['projects','about_me','skills','settings'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- Verify (should list the four tables):
-- select tablename from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public';
