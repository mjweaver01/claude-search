#!/bin/sh
# Builds the window and wraps it in "Blood Search.app" at the top of the repo, so it
# can be opened with a double-click. Nothing is installed anywhere else.
set -eu
cd "$(dirname "$0")/.."

# Use `blood` from the PATH, or say where it is: BLOOD=/path/to/blood ./tools/make-app.sh
BLOOD="${BLOOD:-$(command -v blood || true)}"
for place in "$HOME/.blood/bin/blood" "$HOME/.local/blood/blood"; do
    if [ -z "$BLOOD" ] && [ -x "$place" ]; then BLOOD="$place"; fi
done
if [ -z "$BLOOD" ]; then
    echo "blood was not found. Install Blood, or run: BLOOD=/path/to/blood ./tools/make-app.sh" >&2
    exit 1
fi
APP="Blood Search.app"

"$BLOOD" build --release blood_search.window.main -o ./blood-search-window

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp ./blood-search-window "$APP/Contents/MacOS/blood-search-window"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Blood Search</string>
    <key>CFBundleDisplayName</key>
    <string>Blood Search</string>
    <key>CFBundleIdentifier</key>
    <string>local.blood-search.window</string>
    <key>CFBundleExecutable</key>
    <string>blood-search-window</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSDesktopFolderUsageDescription</key>
    <string>Blood Search reads the names, sizes and dates of what is on your Desktop to show what takes the space. It never reads what is inside a file and never changes anything.</string>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>Blood Search reads the names, sizes and dates of what is in Documents to show what takes the space. It never reads what is inside a file and never changes anything.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Blood Search reads the names, sizes and dates of what is in Downloads to show what takes the space. It never reads what is inside a file and never changes anything.</string>
    <key>NSFileProviderDomainUsageDescription</key>
    <string>Blood Search reads the names, sizes and dates of what is in iCloud Drive and other cloud folders to show what takes the space. It downloads nothing, never reads what is inside a file and never changes anything.</string>
    <key>NSAppDataUsageDescription</key>
    <string>Blood Search reads the names, sizes and dates of the data other apps keep to show what takes the space. It never reads what is inside a file and never changes anything.</string>
</dict>
</plist>
PLIST

echo "Built $PWD/$APP"
