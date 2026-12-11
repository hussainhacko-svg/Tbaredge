#!/bin/zsh
# Builds release artifacts in build/release/:
#   - Tbaredge-<version>.zip   (Sparkle update archive)
#   - Tbaredge-<version>.dmg   (drag-to-Applications disk image)
#   - appcast.xml              (when SPARKLE_PRIVATE_KEY or SPARKLE_KEYCHAIN=1 is set)
#   - SHA256SUMS.txt
#
# Usage:
#   scripts/release.sh [version] [build_number]
#
# Signing & notarization (optional — falls back to ad-hoc if unset):
#   TBAREDGE_SIGN_IDENTITY     Developer ID Application identity
#   APPLE_NOTARY_PROFILE       keychain profile from `xcrun notarytool store-credentials`
#   -- or for CI --
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD
#
# Sparkle (optional):
#   TBAREDGE_SPARKLE_PUBLIC_KEY  public EdDSA key injected into Info.plist
#   SPARKLE_PRIVATE_KEY          private EdDSA key (passed on stdin to generate_appcast)
#   SPARKLE_KEYCHAIN=1           read private EdDSA key from macOS Keychain instead
set -euo pipefail
cd "$(dirname "$0")/.."

plist_version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
plist_build=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Resources/Info.plist)

version=${1:-${TBAREDGE_VERSION:-$plist_version}}
build_num=${2:-${TBAREDGE_BUILD:-$plist_build}}
repo_url=${TBAREDGE_REPO_URL:-"https://github.com/hussainhacko-svg/Tbaredge"}

has_notary=0
if [[ -n "${APPLE_NOTARY_PROFILE:-}" ]]; then
    has_notary=1
elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]]; then
    has_notary=1
fi

notarize_file() {
    local target="$1"
    if [[ -n "${APPLE_NOTARY_PROFILE:-}" ]]; then
        xcrun notarytool submit "$target" --keychain-profile "$APPLE_NOTARY_PROFILE" --wait
    else
        xcrun notarytool submit "$target" \
            --apple-id "$APPLE_ID" \
            --team-id "$APPLE_TEAM_ID" \
            --password "$APPLE_APP_PASSWORD" \
            --wait
    fi
}

# Resolve signing identity up front so both the app bundle and DMG use it.
if [[ -z "${TBAREDGE_SIGN_IDENTITY:-}" ]]; then
    detected_identity=$(security find-identity -p codesigning -v \
        | awk '/Developer ID Application|Apple Development/ { print $2; exit }' || true)
    export TBAREDGE_SIGN_IDENTITY="${detected_identity:--}"
fi

# Use secure timestamps whenever a real signing identity or notarization is requested.
if [[ "${TBAREDGE_SIGN_IDENTITY}" != "-" ]] || [[ "$has_notary" == "1" ]]; then
    export TBAREDGE_TIMESTAMP=1
fi

export TBAREDGE_VERSION="$version"
export TBAREDGE_BUILD="$build_num"

scripts/bundle.sh release

app="build/Tbaredge.app"
out="build/release"
rm -rf "$out"
mkdir -p "$out"

zip_path="$out/Tbaredge-${version}.zip"
dmg_path="$out/Tbaredge-${version}.dmg"

# 1. Create ZIP for Sparkle (and for notarizing the app bundle).
ditto -c -k --sequesterRsrc --keepParent "$app" "$zip_path"

# 2. Notarize and staple the app bundle when credentials are configured, then re-zip.
if [[ "$has_notary" == "1" ]]; then
    echo "notarizing $app..."
    notarize_file "$zip_path"
    xcrun stapler staple "$app"
    rm -f "$zip_path"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$zip_path"
else
    echo "note: notarization skipped (set APPLE_NOTARY_PROFILE or APPLE_ID/APPLE_TEAM_ID/APPLE_APP_PASSWORD)"
fi

# 3. Create drag-to-Applications DMG.
dmg_stage="$(mktemp -d)"
appcast_stage=""
trap 'rm -rf "$dmg_stage" "$appcast_stage"' EXIT
ditto "$app" "$dmg_stage/Tbaredge.app"
ln -s /Applications "$dmg_stage/Applications"
hdiutil create -volname "Tbaredge ${version}" -srcfolder "$dmg_stage" -ov -format UDZO "$dmg_path"

if [[ "${TBAREDGE_SIGN_IDENTITY}" != "-" ]]; then
    codesign --force --timestamp --sign "$TBAREDGE_SIGN_IDENTITY" "$dmg_path"
fi
if [[ "$has_notary" == "1" ]]; then
    echo "notarizing $dmg_path..."
    notarize_file "$dmg_path"
    xcrun stapler staple "$dmg_path"
fi

# 4. Generate Sparkle appcast.xml from the ZIP alone when a signing key is available.
appcast_tool=".build/artifacts/sparkle/Sparkle/bin/generate_appcast"
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" || "${SPARKLE_KEYCHAIN:-0}" == "1" ]]; then
    if [[ ! -x "$appcast_tool" ]]; then
        echo "error: Sparkle generate_appcast not found at $appcast_tool" >&2
        exit 1
    fi
    appcast_stage="$(mktemp -d)"
    cp "$zip_path" "$appcast_stage/"
    appcast_args=(
        --download-url-prefix "${repo_url}/releases/download/v${version}/"
        --link "$repo_url"
        --full-release-notes-url "${repo_url}/releases/tag/v${version}"
        -o "$out/appcast.xml"
    )
    if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
        printf '%s' "$SPARKLE_PRIVATE_KEY" | "$appcast_tool" --ed-key-file - "${appcast_args[@]}" "$appcast_stage"
    else
        "$appcast_tool" "${appcast_args[@]}" "$appcast_stage"
    fi
    rm -rf "$appcast_stage"
    echo "generated $out/appcast.xml"
else
    echo "note: appcast.xml skipped (set SPARKLE_PRIVATE_KEY or SPARKLE_KEYCHAIN=1)"
fi

# 5. Checksums.
(cd "$out" && shasum -a 256 Tbaredge-* > SHA256SUMS.txt)
echo "release artifacts ready in $out:"
ls -lh "$out"
