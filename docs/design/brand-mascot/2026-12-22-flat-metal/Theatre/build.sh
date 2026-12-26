#!/bin/zsh
# Standalone, local study. The actual iOS app is neither built nor launched.
set -euo pipefail
cd "${0:a:h}"
out=${1:?Supply a dedicated absolute output directory}
bundle="$out/OneTwo Theatre.app"
work="$out/work"
mkdir -p "$work" "$bundle/Contents/"{Resources,MacOS}
xcrun -sdk macosx metal -Wall -c Mirror.metal -o "$work/show.air"
xcrun -sdk macosx metallib "$work/show.air" -o "$bundle/Contents/Resources/show.metallib"
xcrun -sdk macosx swiftc -swift-version 6 -O -target arm64-apple-macos26.0 \
  ../Motion.swift ../Painter.swift Programme.swift Pet.swift Playback.swift Stage.swift Theatre.swift \
  -o "$bundle/Contents/MacOS/Theatre"
cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.onetwo.Theatre</string>
  <key>CFBundleExecutable</key><string>Theatre</string>
  <key>CFBundleName</key><string>OneTwo Theatre</string>
  <key>CFBundleDisplayName</key><string>OneTwo Theatre</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>3.0</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
if [[ -f "$work/Theatre.icns" ]]; then
  cp "$work/Theatre.icns" "$bundle/Contents/Resources/"
  plutil -insert CFBundleIconFile -string Theatre "$bundle/Contents/Info.plist"
fi
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
