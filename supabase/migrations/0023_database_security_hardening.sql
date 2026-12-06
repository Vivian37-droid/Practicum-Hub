-- Restrict database functions to the roles that actually use them and make
-- all function name resolution deterministic.
do $$
declare f record;
begin
  for f in
    select n.nspname, p.proname, pg_get_function_identity_arguments(p.oid) args
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
  loop
    execute format('alter function %I.%I(%s) set search_path = public, pg_catalog',
      f.nspname, f.proname, f.args);
    execute format('revoke execute on function %I.%I(%s) from public, anon, authenticated',
      f.nspname, f.proname, f.args);
    execute format('grant execute on function %I.%I(%s) to service_role',
      f.nspname, f.proname, f.args);
  end loop;
end $$;

-- These two read-only helpers are required by the authenticated hub_docs RLS
-- policies. All other RPC functions remain server-only.
grant execute on function public.hub_role() to authenticated;
grant execute on function public.hub_names_allowed() to authenticated;

drop policy if exists docs_int_select on public.hub_docs;
drop policy if exists docs_sup_select on public.hub_docs;
drop policy if exists docs_int_insert on public.hub_docs;
drop policy if exists docs_sup_insert on public.hub_docs;
drop policy if exists docs_int_update on public.hub_docs;
drop policy if exists docs_sup_update on public.hub_docs;
drop policy if exists docs_int_delete on public.hub_docs;
drop policy if exists docs_sup_delete on public.hub_docs;
drop policy if exists docs_names_insert on public.hub_docs;
drop policy if exists docs_names_update on public.hub_docs;

create policy docs_select on public.hub_docs
for select to authenticated
using (
  (select public.hub_role()) = 'supervisor'
  or (
    (select public.hub_role()) = 'intern'
    and (
      (intern_id = (select auth.uid()) and col = any(array[
        'referrals','activities','checkins','selfratings','induction',
        'supervision','shouts','settings','programme','reflections'
      ]::text[]))
      or col = 'resources'
    )
  )
);

create policy docs_insert on public.hub_docs
for insert to authenticated
with check (
  (select public.hub_role()) = 'supervisor'
  or (
    (select public.hub_role()) = 'intern'
    and intern_id = (select auth.uid())
    and col = any(array[
      'referrals','activities','checkins','selfratings','induction','reflections'
    ]::text[])
  )
);

create policy docs_update on public.hub_docs
for update to authenticated
using (
  (select public.hub_role()) = 'supervisor'
  or (
    (select public.hub_role()) = 'intern'
    and intern_id = (select auth.uid())
    and col = any(array[
      'referrals','activities','checkins','selfratings','induction','shouts','reflections'
    ]::text[])
  )
)
with check (
  (select public.hub_role()) = 'supervisor'
  or (
    (select public.hub_role()) = 'intern'
    and intern_id = (select auth.uid())
    and col = any(array[
      'referrals','activities','checkins','selfratings','induction','shouts','reflections'
    ]::text[])
  )
);

create policy docs_delete on public.hub_docs
for delete to authenticated
using (
  (select public.hub_role()) = 'supervisor'
  or (
    (select public.hub_role()) = 'intern'
    and intern_id = (select auth.uid())
    and col = any(array[
      'referrals','activities','checkins','selfratings','induction'
    ]::text[])
  )
);

-- Restrictive policies are ANDed with the access policies above. This ensures
-- nobody can store a real identity unless the department setting is enabled.
create policy docs_names_insert on public.hub_docs
as restrictive for insert to authenticated
with check (col <> 'identities' or (select public.hub_names_allowed()));

create policy docs_names_update on public.hub_docs
as restrictive for update to authenticated
using (true)
with check (col <> 'identities' or (select public.hub_names_allowed()));

drop policy if exists profiles_select on public.hub_profiles;
drop policy if exists profiles_update on public.hub_profiles;

create policy profiles_select on public.hub_profiles
for select to authenticated
using (id = (select auth.uid()) or (select public.hub_role()) = 'supervisor');

create policy profiles_update on public.hub_profiles
for update to authenticated
using ((select public.hub_role()) = 'supervisor')
with check ((select public.hub_role()) = 'supervisor');

insert into public.app_schema_version(version) values (23)
on conflict (version) do update set applied_at = now();
