#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
app="$stage/MintDesk.app/Contents"
mkdir -p dist
mkdir -p "$app/MacOS" "$app/Resources" .cache
python3 package.py
cp dist/mintdesk-local.vsix dist/mintdesk-remote.vsix "$app/Resources/"
python3 -c 'import json; print(json.load(open("local/package.json"))["version"])' > "$app/Resources/local-version"
swiftc -O -module-cache-path .cache Sources/*.swift -o "$app/MacOS/MintDesk"
if [[ -d Assets && "${1:-}" != --demo ]]; then
  python3 Tools/retouch.py "$app/Resources/Mint.frames"
  cp Assets/MintDesk.icns Assets/Breath.frames Assets/Details.frames "$app/Resources/"
else
  echo "Using the bundled sample character."
  swiftc -module-cache-path .cache Tools/Demo.swift -o "$stage/demo"
  "$stage/demo" "$app/Resources"
fi
cat > "$app/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.mintdesk.assistant</string>
<key>CFBundleExecutable</key><string>MintDesk</string>
<key>CFBundleName</key><string>MintDesk</string>
<key>CFBundleIconFile</key><string>MintDesk.icns</string>
<key>CFBundleVersion</key><string>12</string>
<key>CFBundleShortVersionString</key><string>0.8.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$stage/MintDesk.app"
codesign --verify --strict "$stage/MintDesk.app"
if [[ -e dist/MintDesk.app ]]; then mv dist/MintDesk.app "$stage/previous.app"; fi
mv "$stage/MintDesk.app" dist/MintDesk.app
