#!/usr/bin/env bash
# Step 5: compare NEW with the dump (row counts per table) and check links.
. "$(dirname "$0")/lib.sh"
need NEW_DB_URL OLD_REF NEW_REF
[ -s "$DUMP/counts-old.tsv" ] || { echo "Missing dump/counts-old.tsv — run ./1-dump.sh"; exit 1; }

bad=0
while IFS=$'\t' read -r tbl n_old; do
  n_new=$(new -At -c "select count(*) from $(echo "$tbl" | sed -E 's/([^.]+)\.(.+)/"\1"."\2"/')" 2>/dev/null || echo "missing")
  if [ "$n_new" != "$n_old" ]; then echo "  ✗ $tbl: old $n_old, new $n_new"; bad=1; fi
done < "$DUMP/counts-old.tsv"
[ $bad = 0 ] && echo "✓ row counts match ($(wc -l < "$DUMP/counts-old.tsv" | tr -d ' ') tables)"

left=$(new -At -c "select count(*) from storage.buckets") ; echo "  buckets on NEW: $left"
echo "→ private.config:"; new -At -c "select key || ' = ' || case when key like '%secret%' then '(set)' else value end from private.config order by 1" || true
echo "→ cron jobs:";      new -At -c "select jobname || '  ' || schedule from cron.job order by 1" 2>/dev/null || echo "  (pg_cron not enabled)"
echo "→ links still pointing at the OLD project (should be none):"
new -At -v h="$OLD_REF" <<'SQL'
select set_config('mig.h', :'h', false) \g /dev/null
do $$ declare c record; k bigint; h text := current_setting('mig.h'); begin
  for c in select table_schema s, table_name t, column_name col from information_schema.columns
           where table_schema in (select nspname from pg_namespace where nspname in ('public','private'))
             and data_type in ('text','character varying','json','jsonb','ARRAY') loop
    execute format('select count(*) from %I.%I where %I::text like ''%%'' || $1 || ''%%''', c.s, c.t, c.col) into k using h;
    if k > 0 then raise warning '%.%.%: % rows', c.s, c.t, c.col, k; end if;
  end loop; end $$;
SQL
[ $bad = 0 ] && echo "✓ verify done" || { echo "✗ differences above"; exit 1; }
