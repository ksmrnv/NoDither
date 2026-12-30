#!/bin/bash
# Build the same self-contained, ad-hoc signed Apple silicon app as the release.
set -euo pipefail
cd "$(dirname "$0")"
version=1.0.0
name="NoDither-$version-macOS-arm64.zip"
mkdir -p .build
# Stage outside synced folders, which can add Finder metadata before signing.
stage=$(mktemp -d "${TMPDIR:-/tmp}/NoDither-package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/NoDither.app"
bin="$app/Contents/MacOS/NoDither"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cat nodither.swift menu.swift > "$stage/main.swift"
xcrun swiftc -swift-version 5 -O -D MENU_APP -target arm64-apple-macosx13.0 \
    -file-prefix-map "$stage"=. "$stage/main.swift" -o "$bin"
xcrun swift make-icon.swift "$stage/NoDither.iconset"
cp "$stage/NoDither.icns" "$app/Contents/Resources/NoDither.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>NoDither</string>
  <key>CFBundleDisplayName</key><string>NoDither</string>
  <key>CFBundleExecutable</key><string>NoDither</string>
  <key>CFBundleIdentifier</key><string>io.github.ksmrnv.NoDither</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ru</string></array>
  <key>CFBundleIconFile</key><string>NoDither.icns</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --options runtime --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --norsrc --noextattr --keepParent "$app" "$stage/$name"
mv "$stage/$name" .build/
(cd .build && shasum -a 256 "$name" > "$name.sha256" && cat "$name.sha256")
echo "Built .build/$name"
