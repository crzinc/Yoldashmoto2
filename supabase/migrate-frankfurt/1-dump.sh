#!/usr/bin/env bash
# Step 1: read everything from the OLD project into ./dump (read-only on OLD).
. "$(dirname "$0")/lib.sh"
need OLD_DB_URL

echo "→ schemas"
# Our own schemas: everything that is not Postgres' or Supabase's.
SCHEMAS=$(old -At -c "
  select string_agg(nspname, ' ' order by nspname) from pg_namespace
  where nspname not like 'pg\_%' and nspname not in (
    'information_schema','auth','storage','extensions','graphql','graphql_public','realtime',
    '_realtime','_analytics','supabase_functions','supabase_migrations','vault','pgsodium',
    'pgsodium_masks','pgbouncer','net','cron','pgmq','pgtle','repack','topology','tiger','tiger_data')")
echo "   $SCHEMAS"
NFLAGS=(); for s in $SCHEMAS; do NFLAGS+=(-n "$s"); done

echo "→ extensions (pre.sql)"
old -At -c "
  select format('create extension if not exists %I with schema %I;', e.extname, n.nspname)
  from pg_extension e join pg_namespace n on n.oid = e.extnamespace
  where e.extname <> 'plpgsql' order by 1" > "$DUMP/pre.sql"
# Schemas must exist before extensions placed in them.
for s in $SCHEMAS; do echo "create schema if not exists \"$s\";"; done | cat - "$DUMP/pre.sql" > "$DUMP/pre.tmp" && mv "$DUMP/pre.tmp" "$DUMP/pre.sql"

echo "→ schema (tables, functions, RLS, grants)"
pg_dump "$OLD_DB_URL" --schema-only --no-owner --quote-all-identifiers "${NFLAGS[@]}" \
  | sed -E \
      -e 's/^CREATE SCHEMA ("[^"]+");/CREATE SCHEMA IF NOT EXISTS \1;/' \
      -e 's/^(SET transaction_timeout)/-- \1/' \
      -e 's/^(ALTER DEFAULT PRIVILEGES FOR ROLE "supabase_admin")/-- \1/' \
      -e 's/^(COMMENT ON SCHEMA "public")/-- \1/' \
  > "$DUMP/schema.sql"

echo "→ data of our schemas"
pg_dump "$OLD_DB_URL" --data-only --no-owner --quote-all-identifiers "${NFLAGS[@]}" \
  --exclude-table-data='public.spatial_ref_sys' \
  | sed -E -e 's/^(SET transaction_timeout)/-- \1/' > "$DUMP/data.sql"

echo "→ users (auth.users, auth.identities — password hashes included)"
pg_dump "$OLD_DB_URL" --data-only --no-owner --quote-all-identifiers -t auth.users -t auth.identities \
  | sed -E -e 's/^(SET transaction_timeout)/-- \1/' > "$DUMP/data-auth.sql"

echo "→ extras: buckets, storage policies, auth triggers, realtime, cron"
old -At > "$DUMP/extras.sql" <<'SQL'
select '-- storage buckets';
select format(
  'insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values (%L, %L, %L, %L, %L) '
  'on conflict (id) do update set public = excluded.public, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;',
  id, name, public, file_size_limit, allowed_mime_types)
from storage.buckets order by id;

select '-- storage policies';
select format('drop policy if exists %I on %I.%I;', policyname, schemaname, tablename) || E'\n' ||
       format('create policy %I on %I.%I as %s for %s to %s%s%s;',
         policyname, schemaname, tablename, permissive, cmd,
         (select string_agg(quote_ident(r), ', ') from unnest(roles) r),
         coalesce(' using (' || qual || ')', ''),
         coalesce(' with check (' || with_check || ')', ''))
from pg_policies where schemaname = 'storage' order by tablename, policyname;

select '-- triggers on auth/storage tables that call our functions';
select format('drop trigger if exists %I on %I.%I;', t.tgname, n.nspname, c.relname) || E'\n' ||
       pg_get_triggerdef(t.oid) || ';'
from pg_trigger t
join pg_class c on c.oid = t.tgrelid
join pg_namespace n on n.oid = c.relnamespace
join pg_proc p on p.oid = t.tgfoid
join pg_namespace pn on pn.oid = p.pronamespace
where n.nspname in ('auth', 'storage') and not t.tgisinternal
  and pn.nspname not in ('auth', 'storage', 'extensions', 'pg_catalog');

select '-- realtime';
select format(
  'do $$ begin alter publication supabase_realtime add table %I.%I; exception when duplicate_object then null; end $$;',
  schemaname, tablename)
from pg_publication_tables where pubname = 'supabase_realtime' order by 1;
SQL
# Cron jobs only if pg_cron is installed.
if [ "$(old -At -c "select count(*) from pg_extension where extname = 'pg_cron'")" = "1" ]; then
  old -At >> "$DUMP/extras.sql" <<'SQL'
select '-- cron jobs';
select format('select cron.unschedule(%L) where exists (select 1 from cron.job where jobname = %L);', jobname, jobname) || E'\n' ||
       format('select cron.schedule(%L, %L, %L);', jobname, schedule, command)
from cron.job where jobname is not null order by jobname;
SQL
fi

echo "→ row counts (for 5-verify.sh)"
old -At -F $'\t' -c "
  select n.nspname || '.' || c.relname, (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', n.nspname, c.relname), false, true, '')))[1]::text
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where c.relkind = 'r' and (n.nspname = any(string_to_array('$SCHEMAS', ' ')) or (n.nspname, c.relname) in (('auth','users'),('auth','identities')))
    and c.relname <> 'spatial_ref_sys'
  order by 1" > "$DUMP/counts-old.tsv"

ls -lh "$DUMP"
echo "✓ dump ready in $DUMP"
