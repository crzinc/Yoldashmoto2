#!/usr/bin/env bash
# Step 2: load ./dump into the NEW project.
#   ./2-restore.sh          first run: extensions, schema, data, extras
#   ./2-restore.sh --data   cut-over run: wipe the NEW data and load a fresh dump
. "$(dirname "$0")/lib.sh"
need NEW_DB_URL OLD_REF NEW_REF
for f in pre schema data data-auth extras; do [ -s "$DUMP/$f.sql" ] || { echo "Missing dump/$f.sql — run ./1-dump.sh"; exit 1; }; done

if [ "${1:-}" = "--data" ]; then
  echo "→ wiping data on NEW (schema stays)"
  new -f "$HERE/wipe-new.sql"
else
  echo "→ extensions"; new -f "$DUMP/pre.sql"
  echo "→ schema";     new -f "$DUMP/schema.sql"
fi

echo "→ data (triggers and foreign keys paused while loading)"
psql "$NEW_DB_URL" -X -q -v ON_ERROR_STOP=1 --single-transaction \
  -c 'set session_replication_role = replica' \
  -f "$DUMP/data-auth.sql" \
  -f "$DUMP/data.sql"

echo "→ buckets, storage policies, auth triggers, realtime, cron"
new -f "$DUMP/extras.sql"

echo "→ links: $OLD_REF.supabase.co → $NEW_REF.supabase.co"
new -v old_host="$OLD_REF.supabase.co" -v new_host="$NEW_REF.supabase.co" -f "$HERE/rewrite-urls.sql"

echo "✓ restored. Next: node 3-storage.mjs, then ./5-verify.sh"
