-- Replace the old project's host with the new one in every text, json and
-- text[] column of our own schemas (photo links, private.config URLs, ...).
-- Run with: psql -v old_host=OLDREF.supabase.co -v new_host=NEWREF.supabase.co -f rewrite-urls.sql
select set_config('mig.old_host', :'old_host', false), set_config('mig.new_host', :'new_host', false);

do $$
declare
  o text := current_setting('mig.old_host');
  n text := current_setting('mig.new_host');
  c record;
  k bigint;
  total bigint := 0;
begin
  if o = '' or n = '' or o = n then raise exception 'bad hosts: % → %', o, n; end if;
  for c in
    select a.table_schema s, a.table_name t, a.column_name col, a.data_type dt, a.udt_name udt
    from information_schema.columns a
    join information_schema.tables b using (table_schema, table_name)
    where b.table_type = 'BASE TABLE'
      and a.table_schema not in ('pg_catalog','information_schema','auth','storage','extensions','graphql',
        'graphql_public','realtime','_realtime','supabase_functions','supabase_migrations','vault',
        'pgsodium','net','cron','pgbouncer')
      and a.table_schema not like 'pg\_%'
      and (a.data_type in ('text','character varying','json','jsonb') or a.udt_name in ('_text','_varchar'))
  loop
    if c.dt in ('json','jsonb') then
      execute format('update %I.%I set %I = replace(%I::text, $1, $2)::%s where %I::text like ''%%'' || $1 || ''%%''',
        c.s, c.t, c.col, c.col, c.dt, c.col) using o, n;
    elsif c.udt in ('_text','_varchar') then
      execute format('update %I.%I set %I = (select array_agg(replace(x, $1, $2) order by i) from unnest(%I) with ordinality u(x, i)) where array_to_string(%I, chr(1)) like ''%%'' || $1 || ''%%''',
        c.s, c.t, c.col, c.col, c.col) using o, n;
    else
      execute format('update %I.%I set %I = replace(%I, $1, $2) where %I like ''%%'' || $1 || ''%%''',
        c.s, c.t, c.col, c.col, c.col) using o, n;
    end if;
    get diagnostics k = row_count;
    if k > 0 then raise notice '  %.%.%: % rows', c.s, c.t, c.col, k; total := total + k; end if;
  end loop;
  raise notice 'links rewritten: % rows', total;
end $$;
