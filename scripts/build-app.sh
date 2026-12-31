#!/usr/bin/env bash
set -euo pipefail

# Build ClipShot.app (universal by default) into dist/, embed Sparkle.framework,
# and sign with Developer ID (Hardened Runtime + nested Sparkle XPCs) when a
# certificate is available, or ad-hoc otherwise.
#
# Usage:
#   ./scripts/build-app.sh             # Build dist/ClipShot.app
#   ./scripts/build-app.sh --install   # Build and install to ~/Applications/ClipShot.app
#
# Environment overrides:
#   VERSION=1.1.0
#   BUILD_NUMBER=2
#   UNIVERSAL=true|false               # Default: true (arm64 + x86_64)
#   CODE_SIGN_IDENTITY="Developer ID Application: ... (TEAMID)" | "-" | "auto"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ClipShot"
BUNDLE_ID="app.solocraft.clipshot"
PLIST_SRC="$ROOT_DIR/support/Info.plist"
DEFAULT_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST_SRC")"
DEFAULT_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST_SRC")"
VERSION="${VERSION:-$DEFAULT_VERSION}"
BUILD_NUMBER="${BUILD_NUMBER:-$DEFAULT_BUILD}"
UNIVERSAL="${UNIVERSAL:-true}"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
INSTALL_DIR="$HOME/Applications"
INSTALL_FLAG=false

for arg in "$@"; do
    case "$arg" in
        --install)
            INSTALL_FLAG=true
            ;;
        *)
            echo "Unknown argument: $arg" >&2
            exit 1
            ;;
    esac
done

SWIFT_BIN="${SWIFT_BIN:-$( [ -x /usr/bin/swift ] && echo /usr/bin/swift || command -v swift )}"
cd "$ROOT_DIR"

if [[ "$UNIVERSAL" == "true" ]]; then
    echo "==> Building ${APP_NAME} v${VERSION} (release, universal arm64 + x86_64)..."
    "$SWIFT_BIN" build -c release --arch arm64 --arch x86_64
    BIN_PATH="$("$SWIFT_BIN" build -c release --arch arm64 --arch x86_64 --show-bin-path)/${APP_NAME}"
else
    echo "==> Building ${APP_NAME} v${VERSION} (release, native arch)..."
    "$SWIFT_BIN" build -c release
    BIN_PATH="$("$SWIFT_BIN" build -c release --show-bin-path)/${APP_NAME}"
fi

if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

STALE_SOURCE="$(find "$ROOT_DIR/Sources" -name '*.swift' -newer "$BIN_PATH" -print -quit)"
if [[ -n "$STALE_SOURCE" ]]; then
    echo "Error: $BIN_PATH is older than $STALE_SOURCE; clean and rebuild before packaging." >&2
    exit 1
fi

echo "==> Generating AppIcon.icns..."
ICON_PATH="$ROOT_DIR/AppIcon.icns"
"$SWIFT_BIN" "$ROOT_DIR/scripts/generate-icon.swift" "$ICON_PATH"

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources" "$APP_BUNDLE/Contents/Frameworks"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
cp "$PLIST_SRC" "$APP_BUNDLE/Contents/Info.plist"
cp "$ICON_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

# Apply optional VERSION / BUILD_NUMBER overrides cleanly to the bundled Info.plist.
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP_BUNDLE/Contents/Info.plist"

lipo -info "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

# Embed universal Sparkle.framework (same pattern as AbcTab).
SPARKLE_FRAMEWORK="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [[ ! -d "$SPARKLE_FRAMEWORK" ]]; then
    echo "Error: Sparkle.framework not found at $SPARKLE_FRAMEWORK" >&2
    exit 1
fi
ditto "$SPARKLE_FRAMEWORK" "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"

SIGNING_IDENTITY="${CODE_SIGN_IDENTITY:-auto}"
if [[ "$SIGNING_IDENTITY" == "auto" ]]; then
    DETECTED_ID="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -n 1 || true)"
    if [[ -n "$DETECTED_ID" ]]; then
        SIGNING_IDENTITY="$DETECTED_ID"
        echo "==> Using detected Developer ID certificate: $SIGNING_IDENTITY"
    else
        SIGNING_IDENTITY="-"
        echo "==> No Developer ID certificate found — signing with ad-hoc signature."
    fi
fi

xattr -cr "$APP_BUNDLE"

SPARKLE_DST="$APP_BUNDLE/Contents/Frameworks/Sparkle.framework/Versions/Current"
if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc signing ${APP_BUNDLE} and nested Sparkle services..."
    codesign --force --sign - "$SPARKLE_DST/XPCServices/Installer.xpc"
    codesign --force --sign - --preserve-metadata=entitlements "$SPARKLE_DST/XPCServices/Downloader.xpc"
    codesign --force --sign - "$SPARKLE_DST/Autoupdate"
    codesign --force --sign - "$SPARKLE_DST/Updater.app"
    codesign --force --sign - "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
    codesign --force --sign - \
        --identifier "$BUNDLE_ID" \
        --requirements "=designated => identifier \"$BUNDLE_ID\"" \
        "$APP_BUNDLE"
else
    echo "==> Signing ${APP_BUNDLE} and nested Sparkle services with Developer ID (Hardened Runtime + Timestamp)..."
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$SPARKLE_DST/XPCServices/Installer.xpc"
    codesign --force --options runtime --timestamp --preserve-metadata=entitlements --sign "$SIGNING_IDENTITY" "$SPARKLE_DST/XPCServices/Downloader.xpc"
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$SPARKLE_DST/Autoupdate"
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$SPARKLE_DST/Updater.app"
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP_BUNDLE/Contents/Frameworks/Sparkle.framework"
    codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP_BUNDLE"
fi

codesign --verify --deep --strict "$APP_BUNDLE"
echo "==> Successfully built: ${APP_BUNDLE}"

if [[ "$INSTALL_FLAG" == "true" ]]; then
    mkdir -p "$INSTALL_DIR"
    echo "==> Installing to ${INSTALL_DIR}/${APP_NAME}.app..."
    pkill -x "$APP_NAME" 2>/dev/null || true
    rm -rf "$INSTALL_DIR/${APP_NAME}.app"
    ditto "$APP_BUNDLE" "$INSTALL_DIR/${APP_NAME}.app"
    echo "==> Installed to ${INSTALL_DIR}/${APP_NAME}.app"
fi
