#!/usr/bin/env bash
# Build the Mac installer for other people's Macs: sign it with Developer ID, have Apple notarise it,
# and attach the ticket so it opens without a warning, even offline.
#
# Needs both Developer ID certificates (Application and Installer) in the keychain, and:
#   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, APPLE_TEAM_ID
set -euo pipefail

die() {
  echo "notarise-mac: $1" >&2
  exit 1
}
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH APPLE_TEAM_ID; do
  [ -n "${!name:-}" ] || die "set $name and run again"
done
[ -f "$ASC_KEY_PATH" ] || die "ASC_KEY_PATH does not point to a file"

identity() {
  security find-identity -v | sed -nE "s/.*\"($1: .*\\($APPLE_TEAM_ID\\))\".*/\\1/p" | head -1
}
app_id="$(identity "Developer ID Application")"
installer_id="$(identity "Developer ID Installer")"
[ -n "$app_id" ] || die "no Developer ID Application certificate for team $APPLE_TEAM_ID in the keychain"
[ -n "$installer_id" ] || die "no Developer ID Installer certificate for team $APPLE_TEAM_ID in the keychain"

root="$(cd "$(dirname "$0")/.." && pwd)"
package="$root/build/SideMic.pkg"

SIDEMIC_SIGN_ID="$app_id" SIDEMIC_INSTALLER_SIGN_ID="$installer_id" "$root/scripts/build-mac.sh"

auth=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
result="$root/build/notarisation.plist"
xcrun notarytool submit "$package" "${auth[@]}" --wait --timeout 30m --output-format plist > "$result"
status="$(/usr/libexec/PlistBuddy -c 'Print :status' "$result")"
if [ "$status" != "Accepted" ]; then
  xcrun notarytool log "$(/usr/libexec/PlistBuddy -c 'Print :id' "$result")" "${auth[@]}" >&2 || true
  die "Apple answered: $status"
fi

xcrun stapler staple "$package"
xcrun stapler validate "$package"
# The same check macOS makes when someone opens the download.
spctl --assess --type install --verbose=2 "$package"
echo "Ready to share: $package"
