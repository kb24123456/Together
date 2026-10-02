#!/bin/bash
set -euo pipefail

# With no argument: build and verify. With a physical device UDID: also install
# and launch the separate demo app. Never uninstall or replace the production app.
demo_root="$(cd "$(dirname "$0")/.." && pwd)"
demo_derived="${TMPDIR:-/tmp}/TogetherScreenshotDemo"
demo_logs="$demo_root/build/screenshot-demo"
demo_app="$demo_derived/Build/Products/Demo-iphoneos/Together.app"
mkdir -p "$demo_logs"

xcodebuild -project "$demo_root/Together.xcodeproj" \
  -scheme Together-Demo -configuration Demo -destination 'generic/platform=iOS' \
  -derivedDataPath "$demo_derived" \
  -clonedSourcePackagesDirPath "$demo_logs/DerivedData/SourcePackages" \
  -allowProvisioningUpdates build > "$demo_logs/prepare.log" 2>&1 || {
    tail -60 "$demo_logs/prepare.log"
    exit 1
  }

if [[ $# -gt 0 ]]; then
  python3 "$demo_root/scripts/verify_demo_bundle.py" "$demo_app" --device "$1"
  xcrun devicectl device install app --device "$1" "$demo_app"
  xcrun devicectl device process launch --device "$1" com.pigdog.Together.demo
else
  python3 "$demo_root/scripts/verify_demo_bundle.py" "$demo_app"
  echo "Demo app: $demo_app"
fi
