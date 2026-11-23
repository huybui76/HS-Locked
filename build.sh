#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
swift build --configuration release --product ShowLock
bin_dir="$(swift build --configuration release --show-bin-path)"
app="$PWD/dist/HS Locked.app"
resources="$app/Contents/Resources"
iconset="$bin_dir/HSLocked.iconset"
mkdir -p "$app/Contents/MacOS" "$resources" "$iconset"
install -m 755 "$bin_dir/ShowLock" "$app/Contents/MacOS/ShowLock"
install -m 644 Support/Info.plist "$app/Contents/Info.plist"
install -m 644 Support/Artwork/HSLogo.png "$resources/HSLogo.png"
for size in 16 32 128 256 512; do
    double=$((size * 2))
    sips -z "$size" "$size" Support/Artwork/HSLockedIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$double" "$double" Support/Artwork/HSLockedIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns --output "$resources/HSLocked.icns" "$iconset"
codesign --force --sign "${SHOWLOCK_SIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
