#!/bin/sh
# Builds the window and wraps it in "Claude Search.app" in this folder, so it
# can be opened with a double-click. Nothing is installed anywhere else.
set -eu
cd "$(dirname "$0")"

# Use `blood` from the PATH, or say where it is: BLOOD=/path/to/blood ./make-app.sh
BLOOD="${BLOOD:-$(command -v blood || true)}"
for place in "$HOME/.blood/bin/blood" "$HOME/.local/blood/blood"; do
    if [ -z "$BLOOD" ] && [ -x "$place" ]; then BLOOD="$place"; fi
done
if [ -z "$BLOOD" ]; then
    echo "blood was not found. Install Blood, or run: BLOOD=/path/to/blood ./make-app.sh" >&2
    exit 1
fi
APP="Claude Search.app"

"$BLOOD" build --release claude_search.window.main -o ./claude-search-window

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp ./claude-search-window "$APP/Contents/MacOS/claude-search-window"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Claude Search</string>
    <key>CFBundleDisplayName</key>
    <string>Claude Search</string>
    <key>CFBundleIdentifier</key>
    <string>local.claude-search.window</string>
    <key>CFBundleExecutable</key>
    <string>claude-search-window</string>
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
</dict>
</plist>
PLIST

echo "Built $PWD/$APP"
