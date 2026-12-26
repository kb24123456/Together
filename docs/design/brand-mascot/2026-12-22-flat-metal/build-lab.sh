#!/bin/zsh
# Use a dedicated output directory. This app has no Together targets or services.
set -euo pipefail
cd "${0:a:h}"
out=${1:?Provide an absolute output directory}
bundle="$out/OneTwo Motion.app"
mkdir -p "$bundle/Contents/"{Resources,MacOS}
xcrun -sdk macosx metal -Wall -c Flat.metal -o "$out/flat.air"
xcrun -sdk macosx metallib "$out/flat.air" -o "$bundle/Contents/Resources/flat.metallib"
xcrun -sdk macosx swiftc -swift-version 6 -O -target arm64-apple-macos26.0 \
  Motion.swift Live.swift Painter.swift Lab.swift -o "$bundle/Contents/MacOS/Studio"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.onetwo.MotionStudy</string>
  <key>CFBundleExecutable</key><string>Studio</string>
  <key>CFBundleName</key><string>OneTwo Motion</string>
  <key>CFBundleDisplayName</key><string>OneTwo Motion</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>2.0</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
