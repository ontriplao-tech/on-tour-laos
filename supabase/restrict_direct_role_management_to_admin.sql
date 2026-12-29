-- Prevent CEO accounts from directly editing the raw role table.
-- CEO team management remains available through ceo_set_team_role / ceo_remove_team_role.
-- Admins retain direct role-management permissions.
create or replace function public.current_user_is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_roles
    where user_id = (select auth.uid())
      and role = 'admin'
  );
$$;

revoke all on function public.current_user_is_admin() from public, anon;
grant execute on function public.current_user_is_admin() to authenticated;

drop policy if exists "Admins manage roles" on public.user_roles;
create policy "Admins manage roles"
on public.user_roles
for all
to authenticated
using (public.current_user_is_admin())
with check (public.current_user_is_admin());
