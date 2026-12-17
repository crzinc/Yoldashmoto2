# Shared setup for the migration scripts. Sourced, not run.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DUMP="$HERE/dump"
mkdir -p "$DUMP"
[ -f "$HERE/.env" ] || { echo "Missing $HERE/.env — copy .env.example and fill it in."; exit 1; }
set -a; . "$HERE/.env"; set +a

# pg_dump/psql 17 from Homebrew's libpq (keg-only), else whatever is on PATH.
for d in /usr/local/opt/libpq/bin /opt/homebrew/opt/libpq/bin; do [ -x "$d/psql" ] && PATH="$d:$PATH"; done
command -v pg_dump >/dev/null || { echo "pg_dump not found: brew install libpq"; exit 1; }

need() { for v in "$@"; do [ -n "${!v:-}" ] || { echo "Set $v in .env"; exit 1; }; done; }
old() { psql "$OLD_DB_URL" -v ON_ERROR_STOP=1 -X -q "$@"; }
new() { psql "$NEW_DB_URL" -v ON_ERROR_STOP=1 -X -q "$@"; }

# Guard: OLD and NEW must be different projects.
if [ -n "${OLD_DB_URL:-}" ] && [ "${OLD_DB_URL:-}" = "${NEW_DB_URL:-}" ]; then echo "OLD_DB_URL and NEW_DB_URL are the same"; exit 1; fi
if [ -n "${NEW_REF:-}" ] && [ "${NEW_REF}" = "${OLD_REF:-}" ]; then echo "NEW_REF equals OLD_REF"; exit 1; fi
