#!/bin/bash
# Records the footage from a simulator: record.sh <simulator-udid> <derived-data-dir> <Hero|Cook|Plan|Shop ...>
# Needs `build-for-testing` with the TimerWidget extension removed (as in ../tools/capture.sh) and the release `recipes` tool.
# Writes raw/<scene>.mov and .log; each FOOTAGE line minus RECORD_START is a time in the clip.
set -euo pipefail
cd "$(dirname "$0")"
udid=$1 run=$(ls "$2"/Build/Products/*.xctestrun | head -1); shift 2; mkdir -p raw
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState discharging --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3 --operatorName ""
xcrun simctl ui "$udid" appearance light

for scene in "$@"; do
  lib="$PWD/raw/library" log="raw/$scene.log"
  APP_PREVIEW_SPARSE=$([ "$scene" = Plan ] && echo 1) python3 ../tools/seed.py "$lib" >/dev/null
  xcrun simctl io "$udid" recordVideo --codec=h264 --force "raw/$scene.mov" 2>/dev/null & rec=$!
  sleep 1.5; echo "RECORD_START $(python3 -c 'import time; print(time.time())')" >"$log"
  TEST_RUNNER_APP_PREVIEW_LIB="$lib" xcodebuild test-without-building -xctestrun "$run" -destination "id=$udid" \
    -only-testing:"RecipesUITests/PreviewFootageUITests/test$scene" </dev/null >>"$log" 2>&1 & test=$!
  # Stops at the last beat: xcodebuild itself can take another minute to finish.
  for _ in $(seq 100); do grep -qE "FOOTAGE end|Test Case.*failed" "$log" && break; kill -0 $test 2>/dev/null || break; sleep 1; done
  sleep 1.5; kill -INT $rec; wait $rec || true; kill $test 2>/dev/null || true; wait $test 2>/dev/null || true
  grep -E "RECORD_START|FOOTAGE|error:" "$log" || true
done
