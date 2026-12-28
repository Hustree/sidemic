#!/usr/bin/env bash
# Archive the SideMic iPhone app, export it for App Store Connect, validate it,
# and upload it only when --upload is given.
set -euo pipefail

usage() {
  cat >&2 <<'TXT'
Usage: scripts/testflight.sh BUILD_NUMBER [--upload]

  BUILD_NUMBER  A number App Store Connect has not seen for this version, such as 1 or 1.2
  --upload      Send the validated build to App Store Connect

Set these first:
  ASC_KEY_ID     App Store Connect API key ID
  ASC_ISSUER_ID  App Store Connect API issuer ID
  ASC_KEY_PATH   Path to the key's .p8 file
  APPLE_TEAM_ID  Apple Developer team ID
TXT
}

die() {
  echo "testflight: $1" >&2
  exit 1
}

build_number=""
upload=false
for arg in "$@"; do
  case "$arg" in
    --upload) upload=true ;;
    -h | --help) usage; exit 0 ;;
    -*) usage; die "unknown option: $arg" ;;
    *)
      [ -z "$build_number" ] || { usage; die "give only one build number"; }
      build_number="$arg"
      ;;
  esac
done
[ -n "$build_number" ] || { usage; die "build number is missing"; }
[[ "$build_number" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] || die "build number must look like 3 or 1.2.3, not '$build_number'"

missing=()
for name in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH APPLE_TEAM_ID; do
  [ -n "${!name:-}" ] || missing+=("$name")
done
[ "${#missing[@]}" -eq 0 ] || die "set these environment variables and run again: ${missing[*]}"
[ -f "$ASC_KEY_PATH" ] || die "ASC_KEY_PATH does not point to a file: $ASC_KEY_PATH"
# xcodebuild runs from iOS/, so a relative key path has to be made absolute first.
key_path="$(cd "$(dirname "$ASC_KEY_PATH")" && pwd)/$(basename "$ASC_KEY_PATH")"

for tool in xcodegen xcodebuild xcrun; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is not installed or not on PATH"
done

root="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$root/iOS/project.yml" ] || die "iOS/project.yml not found. Merge the iPhone app first."

out="$root/build/testflight/$build_number"
archive="$out/SideMic.xcarchive"
export_dir="$out/export"
options="$out/ExportOptions.plist"
rm -rf "$out"
mkdir -p "$out"

auth=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$key_path"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

cd "$root/iOS"
xcodegen generate
projects=(*.xcodeproj)
[ "${#projects[@]}" -eq 1 ] && [ -d "${projects[0]}" ] || die "expected exactly one .xcodeproj in iOS/"

xcodebuild archive \
  -project "${projects[0]}" \
  -scheme SideMic \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive" \
  "${auth[@]}" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CURRENT_PROJECT_VERSION="$build_number"

# A hard-coded CFBundleVersion in the project would silently ignore the argument.
built="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$archive/Info.plist")" ||
  die "could not read the build number from the archive"
[ "$built" = "$build_number" ] ||
  die "the archive has build number $built, not $build_number. Set CFBundleVersion to \$(CURRENT_PROJECT_VERSION) in iOS/project.yml."

cat >"$options" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$APPLE_TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST

# The export calls rsync with options only Apple's version knows, so Homebrew's must not come first.
PATH="/usr/bin:$PATH" xcodebuild -exportArchive \
  -archivePath "$archive" \
  -exportPath "$export_dir" \
  -exportOptionsPlist "$options" \
  "${auth[@]}"

ipas=("$export_dir"/*.ipa)
[ "${#ipas[@]}" -eq 1 ] && [ -f "${ipas[0]}" ] || die "expected one .ipa in $export_dir"
ipa="${ipas[0]}"

altool_auth=(--api-key "$ASC_KEY_ID" --api-issuer "$ASC_ISSUER_ID" --p8-file-path "$key_path")

xcrun altool --validate-app "$ipa" "${altool_auth[@]}"

if [ "$upload" = true ]; then
  xcrun altool --upload-app -f "$ipa" "${altool_auth[@]}"
  echo "testflight: uploaded build $build_number. Wait for Apple to finish processing it."
else
  echo "testflight: build $build_number passed validation and was not uploaded: $ipa"
fi
