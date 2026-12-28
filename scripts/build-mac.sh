#!/usr/bin/env bash
# Build, test and sign the SideMic driver and Mac app, then make build/SideMic.pkg.
#
#   SIDEMIC_DISPLAY_NAME       name people see in the app and in microphone lists. Default "SideMic".
#   SIDEMIC_SIGN_ID            code signing identity, such as "Developer ID Application: …". Default "-" (ad hoc).
#   SIDEMIC_INSTALLER_SIGN_ID  optional installer signing identity, such as "Developer ID Installer: …".
set -euo pipefail
umask 022

name="${SIDEMIC_DISPLAY_NAME:-SideMic}"
sign_id="${SIDEMIC_SIGN_ID:--}"
installer_id="${SIDEMIC_INSTALLER_SIGN_ID:-}"
# A secure timestamp needs a real certificate. Notarisation requires it.
if [ "$sign_id" = "-" ]; then timestamp="--timestamp=none"; else timestamp="--timestamp"; fi

die() {
  echo "build-mac: $1" >&2
  exit 1
}
for tool in cmake ctest xcodegen xcodebuild pkgbuild productbuild codesign; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is not installed or not on PATH"
done

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/build"
work="$out/pkg-work"
package="$out/SideMic.pkg"

cmake -S "$root/Driver" -B "$out/driver" -DCMAKE_BUILD_TYPE=Release -DSIDEMIC_DEVICE_NAME="$name"
cmake --build "$out/driver" --parallel
ctest --test-dir "$out/driver" --output-on-failure

(cd "$root/Mac" && xcodegen generate)
xcodebuild build -quiet -project "$root/Mac/SideMicMac.xcodeproj" -scheme SideMicMac -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$out/dd" \
  SIDEMIC_DISPLAY_NAME="$name" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO

rm -rf "$work" "$package"
apps="$work/root/Applications"
plugins="$work/root/Library/Audio/Plug-Ins/HAL"
mkdir -p "$apps" "$plugins"
ditto --noextattr --norsrc "$out/dd/Build/Products/Release/SideMic.app" "$apps/SideMic.app"
ditto --noextattr --norsrc "$out/driver/SideMic.driver" "$plugins/SideMic.driver"

# Debug entries hold the folder names of the Mac that built it.
strip -S "$apps/SideMic.app/Contents/MacOS/SideMic"

for bundle in "$plugins/SideMic.driver" "$apps/SideMic.app"; do
  codesign --force --options runtime "$timestamp" --sign "$sign_id" "$bundle"
  codesign --verify --strict "$bundle"
done

# Stop the installer from "relocating" either bundle to another copy it finds on the disk.
pkgbuild --analyze --root "$work/root" "$work/components.plist" >/dev/null
index=0
while /usr/libexec/PlistBuddy -c "Print :$index" "$work/components.plist" >/dev/null 2>&1; do
  # Only app bundles come with the key already.
  /usr/libexec/PlistBuddy -c "Set :$index:BundleIsRelocatable false" "$work/components.plist" 2>/dev/null ||
    /usr/libexec/PlistBuddy -c "Add :$index:BundleIsRelocatable bool false" "$work/components.plist"
  index=$((index + 1))
done
[ "$index" -eq 2 ] || die "expected the app and the driver as package components, found $index"

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$apps/SideMic.app/Contents/Info.plist")"
pkgbuild --root "$work/root" --component-plist "$work/components.plist" --scripts "$root/scripts/pkg" \
  --identifier com.joshuabascos.sidemic.pkg --version "$version" --install-location / --ownership recommended \
  "$work/SideMic-component.pkg"

# pkgbuild asks the installer to reset the permissions of existing folders, /Applications among them.
# Leave the Mac's own folders as they are.
pkgutil --expand "$work/SideMic-component.pkg" "$work/component"
sed -i '' 's/overwrite-permissions="true"/overwrite-permissions="false"/' "$work/component/PackageInfo"
grep -q 'overwrite-permissions="false"' "$work/component/PackageInfo" || die "could not protect folder permissions"
rm "$work/SideMic-component.pkg"
pkgutil --flatten "$work/component" "$work/SideMic-component.pkg"

cat > "$work/requirements.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>os</key><array><string>14.0</string></array>
  <key>arch</key><array><string>arm64</string><string>x86_64</string></array>
</dict>
</plist>
PLIST
sign_args=()
if [ -n "$installer_id" ]; then sign_args=(--sign "$installer_id" --timestamp); fi
# The ${a[@]+…} form keeps an empty array from failing under "set -u" in the system bash.
productbuild --product "$work/requirements.plist" --package "$work/SideMic-component.pkg" \
  ${sign_args[@]+"${sign_args[@]}"} "$package"

echo "Built $package (app and driver signed with: $sign_id)"
