#!/usr/bin/env bash
# Renders every shared component and rebuilds the design system page in Design/System.
# Usage: bin/design-system.sh [simulator-udid]   (default: the booted iPhone simulator)
set -euo pipefail
cd "$(dirname "$0")/.."

udid="${1:-$(xcrun simctl list devices booted | grep -m1 -oE '[0-9A-F-]{36}' || true)}"
[[ -n "$udid" ]] || { echo "❌ boot an iPhone simulator on the pinned iOS version first" >&2; exit 1; }

rm -rf ../../Design/System/components
TEST_RUNNER_DESIGN_CATALOG=1 xcodebuild test \
  -project Recipes.xcodeproj -scheme Recipes \
  -destination "platform=iOS Simulator,id=$udid" \
  -derivedDataPath build-ios CODE_SIGNING_ALLOWED=NO \
  -only-testing:RecipesTests/DesignSystemCatalogTests | grep -E "error:|Test run with" || true

for png in ../../Design/System/components/*.png; do
  width=$(sips -g pixelWidth "$png" | awk '/pixelWidth/ {print $2}')
  sips --resampleWidth $((width * 2 / 3)) "$png" >/dev/null
done
python3 -I ../../Design/System/build.py
echo "✅ open Design/System/index.html"
