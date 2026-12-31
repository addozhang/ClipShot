#!/usr/bin/env bash
set -euo pipefail

# SoloCraft macOS Release, Notarization, Homebrew Sync & Sparkle Appcast Script for ClipShot
#
# Usage:
#   ./scripts/release.sh
#
# Optional env overrides:
#   VERSION=1.1.0
#   BUILD_NUMBER=2
#   UNIVERSAL=true|false
#   CODE_SIGN_IDENTITY="Developer ID Application: ..."
#   NOTARY_KEYCHAIN_PROFILE="solocraft-notary"
#   SPARKLE_KEYCHAIN_ACCOUNT="solocraft"
#   TAP_REPO_DIR="/path/to/homebrew-tap"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

APP_NAME="ClipShot"
APP_PATH="$ROOT/dist/$APP_NAME.app"
NOTARY_PROFILE="${NOTARY_KEYCHAIN_PROFILE:-solocraft-notary}"

echo "==> 1. Building Release $APP_NAME.app..."
./scripts/build-app.sh
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_PATH/Contents/Info.plist")"
DMG_PATH="$ROOT/dist/${APP_NAME}-${VERSION}.dmg"
ZIP_PATH="$ROOT/dist/${APP_NAME}-${VERSION}.zip"
SHA_PATH="$ROOT/dist/${APP_NAME}-${VERSION}.sha256"

echo "==> 2. Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
SIGN_INFO="$(codesign -dvv "$APP_PATH" 2>&1)"
echo "$SIGN_INFO" | grep -E "Identifier=|Authority=|TeamIdentifier=" || true

SIGNING_IDENTITY=""
if echo "$SIGN_INFO" | grep -q "Authority=Developer ID Application"; then
    SIGNING_IDENTITY="$(echo "$SIGN_INFO" | sed -n 's/^Authority=\(Developer ID Application:.*\)$/\1/p' | head -n 1)"
fi

create_dmg() {
    echo "==> Creating distributable DMG ($DMG_PATH)..."
    rm -f "$DMG_PATH"
    STAGING_DIR="$(mktemp -d)"
    cp -R "$APP_PATH" "$STAGING_DIR/$APP_NAME.app"
    ln -s /Applications "$STAGING_DIR/Applications"
    hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING_DIR" -ov -format UDZO "$DMG_PATH" >/dev/null
    rm -rf "$STAGING_DIR"
    if [[ -n "$SIGNING_IDENTITY" ]]; then
        codesign --force --timestamp --sign "$SIGNING_IDENTITY" "$DMG_PATH"
    fi
}

echo "==> 3. Packaging DMG..."
create_dmg

if [[ -n "$SIGNING_IDENTITY" ]]; then
    if xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
        echo "==> 4. Submitting DMG to Apple Notary Service (profile: $NOTARY_PROFILE)..."
        SUBMIT_JSON="$(xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json)"
        STATUS="$(sed -n 's/.*"status" *: *"\([A-Za-z]*\)".*/\1/p' <<<"$SUBMIT_JSON" | head -n1)"
        SUBMIT_ID="$(sed -n 's/.*"id" *: *"\([^"]*\)".*/\1/p' <<<"$SUBMIT_JSON" | head -n1)"

        if [[ "$STATUS" != "Accepted" ]]; then
            echo "❌ Notarization failed with status: ${STATUS:-unknown} (submission: ${SUBMIT_ID:-?})"
            echo "    Details: xcrun notarytool log ${SUBMIT_ID:-<id>} --keychain-profile \"$NOTARY_PROFILE\""
            exit 1
        fi

        echo "==> 5. Stapling notarization ticket to DMG and $APP_NAME.app..."
        xcrun stapler staple "$DMG_PATH"
        if ! xcrun stapler staple "$APP_PATH"; then
            echo "⚠️  Direct app staple failed after DMG notarization; submitting app zip as fallback..."
            rm -f "$ZIP_PATH"
            ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"
            xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
            xcrun stapler staple "$APP_PATH"
            create_dmg
            xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
            xcrun stapler staple "$DMG_PATH"
        fi

        echo "==> 6. Verifying Gatekeeper assessments..."
        spctl --assess --type execute --verbose "$APP_PATH"
        spctl --assess --type open --context context:primary-signature --verbose "$DMG_PATH"
    else
        echo "⚠️  Note: Keychain profile '$NOTARY_PROFILE' not found yet. Skipping cloud notarization."
        echo "   To enable automatic notarization, run once:"
        echo "   xcrun notarytool store-credentials \"$NOTARY_PROFILE\" --apple-id <EMAIL> --team-id <TEAM_ID> --password <APP_SPECIFIC_PASSWORD>"
    fi
else
    echo "⚠️  Built with ad-hoc signature (no Developer ID Application certificate found in Keychain yet)."
fi

echo "==> 7. Creating ZIP archive from $APP_NAME.app..."
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

DMG_SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
echo "$DMG_SHA256  $(basename "$DMG_PATH")" > "$SHA_PATH"

# Sparkle EdDSA signing & appcast generation (matching AbcTab / solocraft.app)
SPARKLE_BIN_DIR="$ROOT/.build/artifacts/sparkle/Sparkle/bin"
SPARKLE_ACCOUNT="${SPARKLE_KEYCHAIN_ACCOUNT:-solocraft}"
APPCAST_PATH="$ROOT/dist/clipshot-appcast.xml"

if [[ -x "$SPARKLE_BIN_DIR/sign_update" ]]; then
    echo "==> 8. Signing DMG with Sparkle EdDSA key (account: $SPARKLE_ACCOUNT)..."
    SPARKLE_SIGNATURE="$("$SPARKLE_BIN_DIR/sign_update" --account "$SPARKLE_ACCOUNT" "$DMG_PATH" 2>/dev/null || true)"
    if [[ -n "$SPARKLE_SIGNATURE" ]]; then
        echo "   Sparkle enclosure: $SPARKLE_SIGNATURE"
    fi
fi

if [[ -x "$SPARKLE_BIN_DIR/generate_appcast" ]]; then
    echo "==> 9. Generating Sparkle appcast ($APPCAST_PATH)..."
    APPCAST_STAGE="$(mktemp -d)"
    cp "$DMG_PATH" "$APPCAST_STAGE/"
    if [[ -f "$ROOT/support/release-notes/${VERSION}.html" ]]; then
        cp "$ROOT/support/release-notes/${VERSION}.html" "$APPCAST_STAGE/${APP_NAME}-${VERSION}.html"
    fi
    "$SPARKLE_BIN_DIR/generate_appcast" \
        --account "$SPARKLE_ACCOUNT" \
        --download-url-prefix "https://solocraft.app/downloads/" \
        --link "https://solocraft.app/clipshot" \
        --maximum-deltas 0 \
        -o "$APPCAST_STAGE/clipshot-appcast.xml" \
        "$APPCAST_STAGE" >/dev/null 2>&1 || true
    if [[ -f "$APPCAST_STAGE/clipshot-appcast.xml" ]]; then
        "$SPARKLE_BIN_DIR/sign_update" --account "$SPARKLE_ACCOUNT" "$APPCAST_STAGE/clipshot-appcast.xml" >/dev/null 2>&1 || true
        cp "$APPCAST_STAGE/clipshot-appcast.xml" "$APPCAST_PATH"
    fi
    rm -rf "$APPCAST_STAGE"
fi

# Optionally sync Casks/clipshot.rb in a local checkout of solocraft-app/homebrew-tap.
TAP_CASK_PATH="${TAP_REPO_DIR:+${TAP_REPO_DIR}/Casks/clipshot.rb}"
if [[ -n "$TAP_CASK_PATH" && -f "$TAP_CASK_PATH" ]]; then
    sed -i '' "s/^  version \".*\"/  version \"$VERSION\"/" "$TAP_CASK_PATH"
    sed -i '' "s/^  sha256 .*/  sha256 \"$DMG_SHA256\"/" "$TAP_CASK_PATH"
    echo "==> Synced Homebrew Cask: $TAP_CASK_PATH"
fi

echo ""
echo "✅ Release artifacts ready (v$VERSION):"
echo "   • App Bundle : $APP_PATH"
echo "   • DMG Image  : $DMG_PATH"
echo "   • ZIP Archive: $ZIP_PATH"
echo "   • SHA256     : $DMG_SHA256"
if [[ -f "$APPCAST_PATH" ]]; then
    echo "   • Appcast XML: $APPCAST_PATH"
fi
if [[ -z "$TAP_CASK_PATH" || ! -f "$TAP_CASK_PATH" ]]; then
    echo ""
    echo "ℹ️  Remember to update Casks/clipshot.rb in solocraft-app/homebrew-tap:"
    echo "   version \"$VERSION\""
    echo "   sha256 \"$DMG_SHA256\""
fi
