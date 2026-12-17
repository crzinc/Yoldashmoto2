-- API guard: spatial_ref_sys (PostGIS reference table) is read-only over the API.
-- Its grants belong to supabase_admin, so they can't be revoked from here.
create or replace function public.ym_pre_request() returns void
language plpgsql stable set search_path = '' as $$
begin
  if coalesce(current_setting('request.path', true), '') like '%spatial_ref_sys%'
     and coalesce(current_setting('request.method', true), 'GET') not in ('GET', 'HEAD', 'OPTIONS') then
    raise exception 'spatial_ref_sys is read-only' using errcode = '42501';
  end if;
end $$;
grant execute on function public.ym_pre_request() to anon, authenticated, service_role;
alter role authenticator set pgrst.db_pre_request = 'public.ym_pre_request';
notify pgrst, 'reload config';
select 'guard installed' as status;
