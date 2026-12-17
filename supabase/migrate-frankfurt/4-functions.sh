#!/usr/bin/env bash
# Step 4: deploy the Edge Functions to NEW and set their secrets.
# Needs: `npx supabase login` once (you sign in in the browser), and
# functions.env (git-ignored) holding the secrets — see functions.env.example.
. "$(dirname "$0")/lib.sh"
need NEW_REF
cd "$HERE/../.."   # repo root — the CLI finds supabase/functions/ here
SB="npx -y supabase@latest"

[ -s "$HERE/functions.env" ] || { echo "Missing functions.env — copy functions.env.example and fill it in."; exit 1; }
echo "→ secrets"
$SB secrets set --project-ref "$NEW_REF" --yes --env-file "$HERE/functions.env"

echo "→ functions"
# notify (DB trigger) and billing (Google Pub/Sub, pg_cron) are called without a user JWT.
$SB functions deploy notify  --project-ref "$NEW_REF" --yes --no-verify-jwt
$SB functions deploy billing --project-ref "$NEW_REF" --yes --no-verify-jwt
$SB functions deploy admin-reset-password --project-ref "$NEW_REF" --yes
$SB functions deploy delete-user          --project-ref "$NEW_REF" --yes
echo "✓ functions deployed"
