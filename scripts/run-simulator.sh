#!/usr/bin/env bash
# Builds SideMic (Debug), then installs and opens it in its own iOS Simulator.
#
#   scripts/run-simulator.sh                   build, install, launch
#   scripts/run-simulator.sh --reset           the same, as a fresh first launch
#   scripts/run-simulator.sh --with-test-mac   the same, plus a stand-in Mac in this Terminal (Ctrl-C stops it)
#
# The two options can be used together. No signing, account or secrets needed.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SIM_NAME="SideMic-Test"
BUNDLE_ID="com.joshuabascos.sidemic"
DISPLAY_NAME="SideMic"

die() { echo "error: $*" >&2; exit 1; }
step() { echo "==> $*"; }

reset=0
test_mac=0
for arg in "$@"; do
    case "$arg" in
        --reset) reset=1 ;;
        --with-test-mac) test_mac=1 ;;
        -h | --help) sed -n '2,9s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
        *) die "unknown option: $arg (try --help)" ;;
    esac
done

xcodebuild -version >/dev/null 2>&1 ||
    die "Xcode is missing or not selected. Install Xcode from the App Store, open it once, then run:
  sudo xcode-select -s /Applications/Xcode.app"
command -v xcodegen >/dev/null 2>&1 || die "XcodeGen is missing. Install it with: brew install xcodegen"
# Xcode 27 shows simulators in Device Hub; earlier versions use Simulator.
developer="$(xcode-select -p)"
simulator_app=""
for app_path in "$developer/Applications/Simulator.app" "$developer/../Applications/DeviceHub.app"; do
    if [ -d "$app_path" ]; then simulator_app="$app_path"; break; fi
done
[ -n "$simulator_app" ] || die "neither Simulator nor Device Hub is inside the selected Xcode. Check: xcode-select -p"

# Prints the id of our simulator, or "create <device type> <runtime>" when there is none.
found="$(xcrun simctl list -j | SIM_NAME="$SIM_NAME" python3 -I -c '
import json, os, re, sys
data = json.load(sys.stdin)
for devices in data["devices"].values():
    for d in devices:
        if d["name"] == os.environ["SIM_NAME"] and d.get("isAvailable"):
            print(d["udid"]); sys.exit()
best = None
for r in data["runtimes"]:
    if r.get("platform") != "iOS" or not r.get("isAvailable"):
        continue
    version = tuple(int(p) for p in r["version"].split("."))
    if version < (17,):
        continue
    for t in r.get("supportedDeviceTypes", []):
        m = re.fullmatch(r"iPhone (\d+)( Pro)?", t["name"])
        if m:
            rank = (version, int(m.group(1)), bool(m.group(2)))
            if best is None or rank > best[0]:
                best = (rank, t["identifier"], r["identifier"])
if best:
    print("create", best[1], best[2])
')"
[ -n "$found" ] || die "no iOS 17 or later simulator runtime with an iPhone. Install one with:
  xcodebuild -downloadPlatform iOS"

case "$found" in
    create\ *)
        read -r _ device_type runtime <<<"$found"
        step "Creating the $SIM_NAME simulator (${device_type##*.})"
        udid="$(xcrun simctl create "$SIM_NAME" "$device_type" "$runtime")"
        ;;
    *) udid="$found" ;;
esac

step "Generating the Xcode project"
xcodegen generate --quiet --spec "$ROOT/iOS/project.yml"

step "Building"
DERIVED="$ROOT/build/sim"
xcodebuild -quiet \
    -project "$ROOT/iOS/SideMic.xcodeproj" -scheme SideMic -configuration Debug \
    -destination "id=$udid" -derivedDataPath "$DERIVED" \
    APP_DISPLAY_NAME="$DISPLAY_NAME" CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
    build
app="$DERIVED/Build/Products/Debug-iphonesimulator/SideMic.app"
[ -d "$app" ] || die "the build finished but there is no app at $app"

if [ "$test_mac" = 1 ]; then
    step "Building the test Mac"
    swift build --package-path "$ROOT/scripts/dev"
    test_mac_bin="$(swift build --package-path "$ROOT/scripts/dev" --show-bin-path)/TestMac"
fi

step "Starting the simulator"
xcrun simctl bootstatus "$udid" -b >/dev/null
open -a "$simulator_app" --args -CurrentDeviceUDID "$udid"

xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
if [ "$reset" = 1 ]; then
    step "Clearing the app and its data"
    xcrun simctl privacy "$udid" reset all "$BUNDLE_ID" >/dev/null 2>&1 || true
    xcrun simctl uninstall "$udid" "$BUNDLE_ID"
    # The pairing is in the Keychain, which outlives an uninstall. This simulator is only ours.
    xcrun simctl keychain "$udid" reset
fi

step "Installing and opening $DISPLAY_NAME"
xcrun simctl install "$udid" "$app"
if [ "$test_mac" = 1 ]; then
    # Skips the system's "Open in ...?" question, so the link lands on the app's own confirmation.
    xcrun simctl spawn "$udid" defaults write com.apple.launchservices.schemeapproval \
        "com.apple.CoreSimulator.CoreSimulatorBridge-->sidemic" -string "$BUNDLE_ID"
fi
xcrun simctl launch "$udid" "$BUNDLE_ID" >/dev/null

if [ "$test_mac" = 1 ]; then
    exec "$test_mac_bin" "$udid"
fi
echo "Ready: $DISPLAY_NAME is open in the $SIM_NAME simulator."
