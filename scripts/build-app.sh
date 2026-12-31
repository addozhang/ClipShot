#!/usr/bin/env bash
set -euo pipefail

# Build ClipShot.app (universal by default) into dist/, Developer ID-signed
# with Hardened Runtime when a certificate is available, ad-hoc otherwise.
#
# Usage:
#   ./scripts/build-app.sh             # Build dist/ClipShot.app
#   ./scripts/build-app.sh --install   # Build and install to ~/Applications/ClipShot.app
#
# Environment overrides:
#   VERSION=1.0.0
#   UNIVERSAL=true|false               # Default: true (arm64 + x86_64)
#   CODE_SIGN_IDENTITY="Developer ID Application: ... (TEAMID)" | "-" | "auto"

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="ClipShot"
BUNDLE_ID="app.solocraft.clipshot"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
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
    echo "==> Building ${APP_NAME} (release, universal arm64 + x86_64)..."
    "$SWIFT_BIN" build -c release --arch arm64 --arch x86_64
    BIN_PATH="$("$SWIFT_BIN" build -c release --arch arm64 --arch x86_64 --show-bin-path)/${APP_NAME}"
else
    echo "==> Building ${APP_NAME} (release, native arch)..."
    "$SWIFT_BIN" build -c release
    BIN_PATH="$("$SWIFT_BIN" build -c release --show-bin-path)/${APP_NAME}"
fi

if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "==> Generating AppIcon.icns..."
ICON_PATH="$ROOT_DIR/AppIcon.icns"
"$SWIFT_BIN" "$ROOT_DIR/scripts/generate-icon.swift" "$ICON_PATH"

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
chmod +x "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"
cp "$ICON_PATH" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

lipo -info "$APP_BUNDLE/Contents/MacOS/${APP_NAME}"

cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Image</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>public.png</string>
                <string>public.jpeg</string>
                <string>public.tiff</string>
                <string>public.heic</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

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

if [[ "$SIGNING_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc signing ${APP_BUNDLE}..."
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    echo "==> Signing ${APP_BUNDLE} with Developer ID (Hardened Runtime + Timestamp)..."
    codesign --force --deep --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$APP_BUNDLE"
fi

codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"

echo "==> Successfully built: ${APP_BUNDLE} (v${VERSION})"

if [[ "$INSTALL_FLAG" == "true" ]]; then
    mkdir -p "$INSTALL_DIR"
    echo "==> Installing to ${INSTALL_DIR}/${APP_NAME}.app..."
    # Stop any running instance gracefully before replacing.
    pkill -x "$APP_NAME" 2>/dev/null || true
    rm -rf "$INSTALL_DIR/${APP_NAME}.app"
    ditto "$APP_BUNDLE" "$INSTALL_DIR/${APP_NAME}.app"
    echo "==> Installed to ${INSTALL_DIR}/${APP_NAME}.app"
fi
