-- Keep privileged RLS lookups out of the exposed public API schema. Public
-- wrappers remain invoker-security and reveal only the caller's own role or
-- the global yes/no identity setting.
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated, service_role;

create or replace function private.hub_role()
returns text
language sql stable security definer
set search_path = ''
as $$
  select role from public.hub_profiles where id = (select auth.uid())
$$;

create or replace function private.hub_names_allowed()
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select coalesce((
    select (data->>'allowNames')::boolean
    from public.hub_docs
    where intern_id = '00000000-0000-0000-0000-000000000000'
      and col = 'config' and id = 'main'
  ), false)
$$;

revoke all on function private.hub_role() from public, anon;
revoke all on function private.hub_names_allowed() from public, anon;
grant execute on function private.hub_role() to authenticated, service_role;
grant execute on function private.hub_names_allowed() to authenticated, service_role;

create or replace function public.hub_role()
returns text
language sql stable security invoker
set search_path = public, pg_catalog
as $$ select private.hub_role() $$;

create or replace function public.hub_names_allowed()
returns boolean
language sql stable security invoker
set search_path = public, pg_catalog
as $$ select private.hub_names_allowed() $$;

revoke execute on function public.hub_role() from public, anon;
revoke execute on function public.hub_names_allowed() from public, anon;
grant execute on function public.hub_role() to authenticated, service_role;
grant execute on function public.hub_names_allowed() to authenticated, service_role;

insert into public.app_schema_version(version) values (24)
on conflict (version) do update set applied_at = now();
