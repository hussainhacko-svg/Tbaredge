#!/bin/zsh
# Builds build/Tbaredge.app, embeds Sparkle.framework, and signs inside-out.
#
# Usage:
#   scripts/bundle.sh            release build
#   scripts/bundle.sh debug      debug build
#
# Optional environment variables:
#   TBAREDGE_SIGN_IDENTITY       codesigning identity (hash/name, or "-" for ad-hoc)
#   TBAREDGE_TIMESTAMP=1         include secure timestamp (required for notarization)
#   TBAREDGE_VERSION             override CFBundleShortVersionString (e.g. 0.3.0)
#   TBAREDGE_BUILD               override CFBundleVersion (e.g. 3)
#   TBAREDGE_SPARKLE_PUBLIC_KEY  set SUPublicEDKey in Info.plist
#   TBAREDGE_UNIVERSAL=1         build universal (arm64 + x86_64) binary
set -euo pipefail
cd "$(dirname "$0")/.."

config=${1:-release}
build_args=(-c "$config" --product Tbaredge)
if [[ "${TBAREDGE_UNIVERSAL:-0}" == "1" ]]; then
    build_args+=(--arch arm64 --arch x86_64)
fi

swift build "${build_args[@]}"
bin_dir="$(swift build "${build_args[@]}" --show-bin-path)"
bin="$bin_dir/Tbaredge"

sparkle_src="$bin_dir/Sparkle.framework"
if [[ ! -d "$sparkle_src" ]]; then
    sparkle_src=".build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
fi
if [[ ! -d "$sparkle_src" ]]; then
    echo "error: Sparkle.framework not found (run swift package resolve)" >&2
    exit 1
fi

app="build/Tbaredge.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"

cp "$bin" "$app/Contents/MacOS/Tbaredge"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
ditto "$sparkle_src" "$app/Contents/Frameworks/Sparkle.framework"

# Ensure the bundled executable finds embedded Frameworks at runtime.
if ! otool -l "$app/Contents/MacOS/Tbaredge" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath @executable_path/../Frameworks "$app/Contents/MacOS/Tbaredge"
fi

plist="$app/Contents/Info.plist"
if [[ -n "${TBAREDGE_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $TBAREDGE_VERSION" "$plist"
fi
if [[ -n "${TBAREDGE_BUILD:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $TBAREDGE_BUILD" "$plist"
fi
if [[ -n "${TBAREDGE_SPARKLE_PUBLIC_KEY:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $TBAREDGE_SPARKLE_PUBLIC_KEY" "$plist"
fi

if [[ "${TBAREDGE_SIGN_IDENTITY:-}" == "-" ]]; then
    identity=""
else
    identity=${TBAREDGE_SIGN_IDENTITY:-$(security find-identity -p codesigning -v \
        | awk '/Developer ID Application|Apple Development/ { print $2; exit }')}
fi

if [[ "${TBAREDGE_TIMESTAMP:-0}" == "1" ]]; then
    timestamp_flag="--timestamp"
else
    timestamp_flag="--timestamp=none"
fi

sign_item() {
    local target="$1"
    if [[ -n "$identity" ]]; then
        codesign --force --options runtime "$timestamp_flag" --sign "$identity" "$target"
    else
        codesign --force --sign - "$target"
    fi
}

if [[ -z "$identity" ]]; then
    echo "warning: no signing identity found; ad-hoc signing" >&2
fi

# Sign Sparkle nested components inside-out before signing the app bundle.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
for nested in \
    "$sparkle/Versions/B/XPCServices/Installer.xpc" \
    "$sparkle/Versions/B/XPCServices/Downloader.xpc" \
    "$sparkle/Versions/B/Autoupdate" \
    "$sparkle/Versions/B/Updater.app" \
    "$sparkle"
do
    [[ -e "$nested" ]] && sign_item "$nested"
done

sign_item "$app"
codesign --verify --deep --strict "$app"
echo "built $app"
