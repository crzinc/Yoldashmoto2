#!/usr/bin/env bash
# Google Play phone screenshots from a running Android emulator / device.
# Usage: tool/store_screenshots.sh [lang] [device]   (lang: ru | az | en)
set -euo pipefail
cd "$(dirname "$0")/.."
LANG_CODE=${1:-ru}
DEV=${2:-emulator-5554}
ADB=${ADB:-adb}
OUT=store/screenshots/$LANG_CODE
mkdir -p "$OUT"
KEY=$(python3 -c "import json;print(json.load(open('config/prod.json')).get('GOOGLE_MAPS_ANDROID_KEY',''))" 2>/dev/null || true)

# Clean status bar.
$ADB -s "$DEV" shell settings put global sysui_demo_allowed 1
for c in "enter" "clock -e hhmm 0941" "battery -e level 100 -e plugged false" \
         "network -e wifi show -e level 4" "network -e mobile show -e level 4 -e datatype none" \
         "notifications -e visible false"; do
  # shellcheck disable=SC2086
  $ADB -s "$DEV" shell am broadcast -a com.android.systemui.demo -e command $c >/dev/null
done
$ADB -s "$DEV" emu geo fix 49.8671 40.4093 >/dev/null 2>&1 || true

# Grant permissions as soon as the test app is installed.
( for _ in $(seq 1 120); do
    for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS; do
      $ADB -s "$DEV" shell pm grant app.yoldashmoto android.permission.$p >/dev/null 2>&1 || true
    done
    sleep 1
  done ) &
GRANTER=$!
trap 'kill $GRANTER 2>/dev/null || true; $ADB -s "$DEV" shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null || true' EXIT

# Local preview: an unusable backend URL keeps the app on demo data.
flutter test integration_test/store_screenshots_test.dart -d "$DEV" \
  --dart-define=SHOT_LANG="$LANG_CODE" \
  --dart-define=SUPABASE_URL=https://xyzcompany.supabase.co --dart-define=SUPABASE_ANON_KEY=demo \
  --dart-define=GOOGLE_MAPS_ANDROID_KEY="$KEY" 2>&1 |
while IFS= read -r line; do
  echo "$line"
  if [[ "$line" =~ SHOT\ ([0-9a-z_]+) ]]; then
    $ADB -s "$DEV" exec-out screencap -p > "$OUT/${BASH_REMATCH[1]}.png"
    echo "  → $OUT/${BASH_REMATCH[1]}.png"
  fi
done
