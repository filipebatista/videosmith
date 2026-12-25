#!/usr/bin/env bash
# Builds Videosmith.app for Apple Silicon and Intel, and installs it to ~/Applications.
#   ./build.sh          build and install
#   ./build.sh --dmg    also make build/Videosmith.dmg to install on other Macs
# When vendor/ffmpeg exists (run ./fetch-ffmpeg.sh once), it is bundled inside
# the app, so other Macs don't need ffmpeg installed.
# The version comes from $VERSION, or else from the latest git tag.
set -euo pipefail
cd "$(dirname "$0")"

MAKE_DMG=0
if [ "${1:-}" = "--dmg" ]; then MAKE_DMG=1; fi

VERSION="${VERSION:-$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-1.1}"

mkdir -p build
swiftc -swift-version 5 -O -target arm64-apple-macos12 -o build/Videosmith-arm64 Sources/*.swift Sources/Views/*.swift
swiftc -swift-version 5 -O -target x86_64-apple-macos12 -o build/Videosmith-x86_64 Sources/*.swift Sources/Views/*.swift
lipo -create -output build/Videosmith build/Videosmith-arm64 build/Videosmith-x86_64
rm -f build/Videosmith-arm64 build/Videosmith-x86_64

APP="build/Videosmith.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/Videosmith "$APP/Contents/MacOS/Videosmith"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp bin/videosmith "$APP/Contents/Resources/videosmith"

# macOS 26 draws the layered icon in Assets.car. actool (Xcode 26 or later) also
# makes an AppIcon.icns with the classic shape for older macOS. If actool isn't
# available, the plain AppIcon.icns copied above is used.
ICON_TMP=$(mktemp -d)
if xcrun actool Icon/AppIcon.icon --compile "$ICON_TMP" --platform macosx \
        --minimum-deployment-target 12.0 --app-icon AppIcon \
        --output-partial-info-plist "$ICON_TMP/partial.plist" >"$ICON_TMP/actool.log" 2>&1 \
        && [ -f "$ICON_TMP/Assets.car" ]; then
    cp "$ICON_TMP/Assets.car" "$APP/Contents/Resources/Assets.car"
    if [ -f "$ICON_TMP/AppIcon.icns" ]; then
        cp "$ICON_TMP/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
    fi
    echo "Compiled the layered icon"
else
    echo "Note: could not compile Icon/AppIcon.icon (needs Xcode 26), using AppIcon.icns only."
fi
rm -rf "$ICON_TMP"

if [ -x vendor/ffmpeg ]; then
    cp vendor/ffmpeg "$APP/Contents/MacOS/ffmpeg"
    mkdir -p "$APP/Contents/Resources/Licenses/licenses"
    cp LICENSE NOTICE THIRD-PARTY-NOTICES.md ffmpeg-sources.txt "$APP/Contents/Resources/Licenses/"
    cp licenses/*.txt "$APP/Contents/Resources/Licenses/licenses/"
    echo "Bundled ffmpeg and its licenses"
else
    echo "Note: vendor/ffmpeg not found, so the app will need ffmpeg installed. Run ./fetch-ffmpeg.sh to bundle it."
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Videosmith</string>
    <key>CFBundleDisplayName</key>
    <string>Videosmith</string>
    <key>CFBundleIdentifier</key>
    <string>com.filipebaptista.videosmith</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Filipe Baptista</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>Videosmith</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>LSMinimumSystemVersion</key>
    <string>12.0</string>
    <key>LSUIElement</key>
    <false/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Video</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>com.apple.quicktime-movie</string>
                <string>public.mpeg-4</string>
                <string>com.apple.m4v-video</string>
                <string>org.webmproject.webm</string>
                <string>org.matroska.mkv</string>
            </array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Folder</string>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.folder</string>
            </array>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>org.webmproject.webm</string>
            <key>UTTypeDescription</key>
            <string>WebM video</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.movie</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>webm</string>
                </array>
                <key>public.mime-type</key>
                <string>video/webm</string>
            </dict>
        </dict>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>org.matroska.mkv</string>
            <key>UTTypeDescription</key>
            <string>Matroska video</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.movie</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>mkv</string>
                </array>
                <key>public.mime-type</key>
                <string>video/x-matroska</string>
            </dict>
        </dict>
    </array>
</dict>
</plist>
PLIST

# Ad-hoc signature: Apple Silicon refuses to run unsigned code.
codesign --force --deep -s - "$APP"
echo "Built $APP $VERSION"

mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Videosmith.app"
# Remove the copy installed under the app's old name.
rm -rf "$HOME/Applications/VideoConverter.app"
cp -R "$APP" "$HOME/Applications/Videosmith.app"
echo "Installed to $HOME/Applications/Videosmith.app"

if [ "$MAKE_DMG" = 1 ]; then
    STAGE=$(mktemp -d)
    trap 'rm -rf "$STAGE"' EXIT
    cp -R "$APP" "$STAGE/Videosmith.app"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "Videosmith" -srcfolder "$STAGE" -format UDZO -ov build/Videosmith.dmg >/dev/null
    echo "Made build/Videosmith.dmg"
fi
