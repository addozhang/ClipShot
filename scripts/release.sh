#!/usr/bin/env bash
set -euo pipefail

# SoloCraft macOS Release & Notarization Script for ClipShot
#
# Usage:
#   1. Ensure your "Developer ID Application" certificate is installed in Keychain.
#   2. Store your notarization credentials once in Keychain:
#      xcrun notarytool store-credentials "solocraft-notary" \
#        --apple-id "YOUR_APPLE_ID_EMAIL" \
#        --team-id "YOUR_TEAM_ID" \
#        --password "YOUR_APP_SPECIFIC_PASSWORD"
#   3. Run:
#      ./scripts/release.sh
#
# Without a Developer ID certificate the script still produces ad-hoc
# artifacts (Gatekeeper requires one-time approval via xattr / Open Anyway).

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
if [[ -z "$TAP_CASK_PATH" || ! -f "$TAP_CASK_PATH" ]]; then
    echo ""
    echo "ℹ️  Remember to update Casks/clipshot.rb in solocraft-app/homebrew-tap:"
    echo "   version \"$VERSION\""
    echo "   sha256 \"$DMG_SHA256\""
fi
