-- Cut-over only: empty the NEW project's data before loading a fresh dump.
-- Keeps tables, functions, policies and storage files. Never run on OLD.
do $$
declare t text;
begin
  select string_agg(format('%I.%I', n.nspname, c.relname), ', ') into t
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.relkind in ('r','p')
    and n.nspname not in ('pg_catalog','information_schema','auth','storage','extensions','graphql',
      'graphql_public','realtime','_realtime','supabase_functions','supabase_migrations','vault',
      'pgsodium','net','cron','pgbouncer','topology')
    and n.nspname not like 'pg\_%'
    and c.relname <> 'spatial_ref_sys';
  if t is not null then execute 'truncate ' || t || ' restart identity cascade'; end if;
  truncate auth.users cascade;
end $$;
