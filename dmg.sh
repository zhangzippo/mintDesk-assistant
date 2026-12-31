#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=dist/MintDesk.app
codesign --verify --strict "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
target="dist/MintDesk-$version-macOS.dmg"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/image"
ditto --norsrc "$app" "$stage/image/MintDesk.app"
cp Docs/首次启动.txt "$stage/image/"
ln -s /Applications "$stage/image/Applications"
hdiutil create -quiet -volname "MintDesk $version" -srcfolder "$stage/image" -format UDZO -fs HFS+ "$stage/package.dmg"
hdiutil verify -quiet "$stage/package.dmg"
mv "$stage/package.dmg" "$target"
shasum -a 256 "$target"
