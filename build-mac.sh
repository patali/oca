#!/bin/bash
# Builds oca for the Mac: dist/oca.app, and dist/oca-<version>-macos.zip to hand out.
#
# Needs an Apple Silicon Mac with macOS 15 or newer, Blood (https://blood-lang.org) and the
# Xcode Command Line Tools 16.3 or newer (xcode-select --install).
#
#   ./build-mac.sh                 check, test, build and package
#   ./build-mac.sh --skip-tests    the same without the tests
#   ./build-mac.sh --install       also put oca.app into ~/Applications
set -euo pipefail
cd "$(dirname "$0")"

tests=yes
install=no
for word in "$@"; do
    case "$word" in
        --skip-tests) tests=no ;;
        --install) install=yes ;;
        *) echo "usage: ./build-mac.sh [--skip-tests] [--install]" >&2; exit 2 ;;
    esac
done

[ "$(uname -s)" = Darwin ] || { echo "This builds the Mac version, so it has to run on a Mac." >&2; exit 1; }
command -v blood >/dev/null || { echo "blood was not found on the PATH." >&2; exit 1; }
xcode-select -p >/dev/null 2>&1 || { echo "Install the Command Line Tools first: xcode-select --install" >&2; exit 1; }

version=$(sed -n 's/^ *version: *"\([^"]*\)".*/\1/p' package.blood | head -1)
[ -n "$version" ] || { echo "package.blood names no version." >&2; exit 1; }

blood check
[ "$tests" = no ] || blood test
blood build oca.main -o oca

# The bundle. The window and the command line are the same program under two names: a Mac
# starts oca-ui, and that name opens the window.
app=dist/oca.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp oca "$app/Contents/MacOS/oca"
cp oca "$app/Contents/MacOS/oca-ui"
cp assets/oca.icns "$app/Contents/Resources/oca.icns"
cp README.md "$app/Contents/Resources/README.md"

# The oldest macOS the program itself says it runs on.
oldest=$(otool -l oca | awk '$1 == "minos" { print $2; exit }')
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>io.github.patali.oca</string>
    <key>CFBundleName</key><string>oca</string>
    <key>CFBundleDisplayName</key><string>oca</string>
    <key>CFBundleExecutable</key><string>oca-ui</string>
    <key>CFBundleIconFile</key><string>oca</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>${oldest:-15.0}</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist" >/dev/null

# Signed without a certificate: enough for this Mac, and Apple Silicon runs nothing unsigned.
codesign --force --sign - "$app/Contents/MacOS/oca"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

zip="dist/oca-$version-macos.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "$app"
echo "$zip  $(stat -f %z "$zip") bytes"

if [ "$install" = yes ]; then
    mkdir -p "$HOME/Applications"
    if pgrep -f "$HOME/Applications/oca.app/Contents/MacOS/" >/dev/null; then
        echo "oca is open. Close it and run this again to install." >&2
        exit 3
    fi
    rm -rf "$HOME/Applications/oca.app"
    ditto "$app" "$HOME/Applications/oca.app"
    echo "installed in ~/Applications"
fi
