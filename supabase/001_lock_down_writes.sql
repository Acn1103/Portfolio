-- ════════════════════════════════════════════════════════════════════
-- 001 — Lock down writes to the admin account
--
-- BEFORE: every table and the storage bucket allowed INSERT/UPDATE/DELETE
--         for anyone holding the public (publishable) key, which is
--         embedded in index.html. Anyone could deface or wipe the site.
-- AFTER:  everyone can still READ; only signed-in users on the `admins`
--         allowlist can WRITE.
--
-- HOW TO RUN (once):
--   1. Supabase → Authentication → Users → "Add user" → create your admin
--      account (email + strong password, tick "Auto Confirm User").
--   2. Replace YOUR-ADMIN-EMAIL at the bottom of this file with that email.
--   3. Supabase → SQL Editor → New query → paste this whole file → Run.
--   4. Recommended: Authentication → Sign In / Providers → turn OFF
--      "Allow new users to sign up". (The allowlist already blocks
--      strangers from writing; this also stops junk accounts.)
--
-- Safe to re-run: every statement is idempotent.
-- ════════════════════════════════════════════════════════════════════

begin;

-- ── Admin allowlist ─────────────────────────────────────────────────
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;   -- no policies → not readable via the API

-- SECURITY DEFINER so policies can consult the allowlist without exposing it.
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.admins where user_id = auth.uid()) $$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- ── Tables: drop the open write policies, add admin-only ones ─────────
do $$
declare t text;
begin
  foreach t in array array['projects','about_me','skills','settings'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "anon write"  on public.%I', t);
    execute format('drop policy if exists "admin write" on public.%I', t);
    execute format('create policy "admin write" on public.%I for all to authenticated '
                   'using (public.is_admin()) with check (public.is_admin())', t);
    -- keep / recreate public read
    execute format('drop policy if exists "public read" on public.%I', t);
    execute format('create policy "public read" on public.%I for select using (true)', t);
  end loop;
end $$;

-- ── Storage bucket ──────────────────────────────────────────────────
drop policy if exists "anon upload"  on storage.objects;
drop policy if exists "anon update"  on storage.objects;
drop policy if exists "anon delete"  on storage.objects;
drop policy if exists "admin upload" on storage.objects;
drop policy if exists "admin update" on storage.objects;
drop policy if exists "admin delete" on storage.objects;

create policy "admin upload" on storage.objects for insert to authenticated
  with check (bucket_id = 'portfolio-media' and public.is_admin());
create policy "admin update" on storage.objects for update to authenticated
  using      (bucket_id = 'portfolio-media' and public.is_admin())
  with check (bucket_id = 'portfolio-media' and public.is_admin());
create policy "admin delete" on storage.objects for delete to authenticated
  using      (bucket_id = 'portfolio-media' and public.is_admin());
-- "public read" on storage.objects is kept as-is (images/CV stay public).

-- ── Add yourself to the allowlist ───────────────────────────────────
insert into public.admins (user_id)
select id from auth.users where email = 'YOUR-ADMIN-EMAIL'
on conflict do nothing;

commit;

-- Verify (should return exactly one row — your account):
-- select u.email from public.admins a join auth.users u on u.id = a.user_id;
