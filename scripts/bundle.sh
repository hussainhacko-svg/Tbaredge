#!/bin/zsh
# Builds build/Tbaredge.app and signs it.
# Signing with a real identity (not ad-hoc) keeps macOS permissions such as
# Accessibility across rebuilds. Override with TBAREDGE_SIGN_IDENTITY=<hash or name>.
#
#   scripts/bundle.sh            release build
#   scripts/bundle.sh debug      debug build
set -euo pipefail
cd "$(dirname "$0")/.."

config=${1:-release}
swift build -c "$config" --product Tbaredge
bin="$(swift build -c "$config" --show-bin-path)/Tbaredge"

app=build/Tbaredge.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Tbaredge"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"

identity=${TBAREDGE_SIGN_IDENTITY:-$(security find-identity -p codesigning -v \
    | awk '/Developer ID Application|Apple Development/ { print $2; exit }')}
if [[ -n "$identity" ]]; then
    codesign --force --options runtime --timestamp=none --sign "$identity" "$app"
else
    echo "warning: no signing identity found; ad-hoc signing (permissions reset on every rebuild)" >&2
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
echo "built $app"
