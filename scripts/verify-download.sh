#!/bin/bash
# Check a downloaded SideMic.pkg before you install it.
#
#   scripts/verify-download.sh /path/to/SideMic.pkg
#
# It only reads. It never installs, never asks for your password and works on a private copy.
# Exit status: 0 all checks passed, 1 at least one check failed, 2 the check could not run.
set -u
export LC_ALL=C
# Use the tools that come with macOS, not whatever else is on your PATH.
PATH=/usr/bin:/bin:/usr/sbin:/sbin

team="428N8D5227"
app="Applications/SideMic.app"
driver="Library/Audio/Plug-Ins/HAL/SideMic.driver"

die() {
  echo "verify-download: $1" >&2
  exit 2
}
failures=0
skipped=0
pass() { echo "PASS  $1"; }
fail() {
  echo "FAIL  $1"
  failures=$((failures + 1))
}
skip() {
  echo "SKIP  $1"
  skipped=$((skipped + 1))
}
section() {
  echo
  echo "== $1"
}
# Indent text from the package and make control characters visible.
show() { cat -v | sed 's/^/      /'; }

[ $# -eq 1 ] || die "give one path: $0 /path/to/SideMic.pkg"
[ -f "$1" ] || die "no file at: $1"
root="$(cd "$(dirname "$0")/.." && pwd)" || die "cannot find the repository folder"
sums="$root/docs/checksums.txt"
[ -f "$sums" ] || die "missing $sums (run the script from a full copy of the repository)"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/sidemic-verify.XXXXXX")" || die "cannot make a temporary folder"
# Called by the trap below.
# shellcheck disable=SC2329
cleanup() {
  chmod -R u+rwx "$tmp" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 2' HUP INT TERM

pkg="$tmp/SideMic.pkg"
cat -- "$1" > "$pkg" || die "cannot read: $1"

# Apple's developer tools are optional. Asking first avoids the "install tools" window.
devtools=no
if xcode-select -p >/dev/null 2>&1; then devtools=yes; fi

section "Checksum"
sum="$(shasum -a 256 "$pkg" | awk '{print $1}')"
echo "      SHA-256 $sum"
version="$(awk -v sum="$sum" '$1 == sum {print $2; exit}' "$sums")"
if [ -n "$version" ]; then
  pass "matches the published SideMic $version"
else
  fail "not in docs/checksums.txt (a changed file, or a release newer than your copy of the repository)"
fi

section "Installer signature"
signature="$(pkgutil --check-signature "$pkg" 2>&1)"
signed=$?
if [ $signed -eq 0 ] && echo "$signature" | grep -q 'Status: signed by a developer certificate issued by Apple for distribution'; then
  pass "signed with an Apple distribution certificate"
else
  fail "no valid Apple installer signature"
  echo "$signature" | show
fi
if [ $signed -eq 0 ] && echo "$signature" | grep -Eq "^ *1\. Developer ID Installer: .*\($team\)\$"; then
  pass "installer signed by team $team"
else
  fail "installer is not signed by team $team"
fi

section "Notarisation"
assessment="$(spctl --assess --type install -vv "$pkg" 2>&1)"
assessed=$?
if [ $assessed -eq 0 ] && echo "$assessment" | grep -q '^source=Notarized Developer ID' &&
  ! echo "$assessment" | grep -q 'security disabled'; then
  pass "Gatekeeper accepts it as notarised by Apple"
else
  fail "Gatekeeper does not confirm notarisation"
  echo "$assessment" | show
fi
if [ $devtools = yes ] && xcrun --find stapler >/dev/null 2>&1; then
  if xcrun stapler validate "$pkg" >/dev/null 2>&1; then
    pass "the notarisation ticket is attached to the file"
  else
    fail "no valid notarisation ticket is attached"
  fi
else
  skip "attached ticket not checked: stapler needs Apple's Command Line Tools (the Gatekeeper result above still counts)"
fi

finish() {
  echo
  if [ "$failures" -eq 0 ]; then
    echo "RESULT: PASS ($skipped skipped)"
    exit 0
  fi
  echo "RESULT: FAIL ($failures failed, $skipped skipped). Do not install this file."
  exit 1
}

section "Package contents"
x="$tmp/expanded"
if ! pkgutil --expand-full "$pkg" "$x" >/dev/null 2>&1; then
  fail "the package cannot be opened, so its contents were not checked"
  finish
fi
component="$x/SideMic-component.pkg"
top="$(cd "$x" && find . -mindepth 1 -maxdepth 1 | sort | tr '\n' ' ')"
inner="$(cd "$component" 2>/dev/null && find . -mindepth 1 -maxdepth 1 | sort | tr '\n' ' ')"
if [ "$top" = "./Distribution ./SideMic-component.pkg " ] &&
  { [ "$inner" = "./Bom ./PackageInfo ./Payload ./Scripts " ] || [ "$inner" = "./Bom ./PackageInfo ./Payload " ]; }; then
  pass "one component, nothing extra in the package"
else
  fail "unexpected package layout: $(echo "$top/ $inner" | cat -v)"
fi
if [ ! -d "$component/Payload" ]; then
  fail "no payload to inspect"
  finish
fi
if grep -Eq '<script([[:space:]/>]|$)|<installation-check|system\.run' "$x/Distribution"; then
  fail "the installer description runs its own code"
  show < "$x/Distribution"
else
  pass "no code in the installer description"
fi

location="$(sed -n 's/.* install-location="\([^"]*\)".*/\1/p' "$component/PackageInfo" | head -1)"
if [ "$location" = "/" ]; then
  pass "installs relative to the top of the disk"
else
  fail "unexpected install location: $(echo "$location" | cat -v)"
fi

echo "      Files it would install:"
outside=0
while IFS= read -r -d '' file; do
  file="${file#./}"
  link=""
  bad=no
  if [ -L "$component/Payload/$file" ]; then
    link=" -> $(readlink "$component/Payload/$file") (link)"
    bad=yes
  fi
  printf '/%s%s\n' "$file" "$link" | show
  case "$file" in
    "$app"/* | "$driver"/*) ;;
    *) bad=yes ;;
  esac
  if [ $bad = yes ]; then outside=$((outside + 1)); fi
done < <(cd "$component/Payload" && find . ! -type d -print0)
if [ "$outside" -eq 0 ]; then
  pass "every file goes inside /$app or /$driver, and there are no links"
else
  fail "$outside entries are links or go outside /$app and /$driver"
fi
listed="$(lsbom -s "$component/Bom" | sort)"
present="$(cd "$component/Payload" && find . | sort)"
if [ "$listed" = "$present" ]; then
  pass "the file list in the package matches its payload"
else
  fail "the file list in the package does not match its payload"
fi
if lsbom -p m "$component/Bom" | grep -Eq '[2-7][0-7]{3}$'; then
  fail "a file would be installed with set-user or set-group rights"
else
  pass "no set-user or set-group files"
fi

section "Install scripts"
scripts=0
if [ -d "$component/Scripts" ]; then
  while IFS= read -r -d '' file; do
    scripts=$((scripts + 1))
    echo "      --- ${file#"$component/Scripts/"} (runs as root during install) ---" | cat -v
    show < "$file"
    echo "      --- end ---"
  done < <(find "$component/Scripts" ! -type d -print0)
fi
if [ "$scripts" -eq 0 ]; then
  pass "there are none"
elif [ "$scripts" -eq 1 ] && [ ! -L "$component/Scripts/postinstall" ] &&
  cmp -s "$component/Scripts/postinstall" "$root/scripts/pkg/postinstall"; then
  pass "the only script is the same as scripts/pkg/postinstall in this repository"
else
  fail "the install scripts differ from scripts/pkg in this repository"
fi

check_bundle() {
  local path="$1" identifier="$2" bundle="$component/Payload/$1" binary details entitlements requirement libraries others
  section "/$path"
  binary="$bundle/Contents/MacOS/SideMic"
  if [ ! -f "$binary" ]; then
    fail "missing"
    return
  fi
  echo "      version $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$bundle/Contents/Info.plist" 2>&1 | cat -v)"
  if codesign --verify --deep --strict "$bundle" >/dev/null 2>&1; then
    pass "code signature is intact"
  else
    fail "code signature is broken or missing"
  fi
  requirement="=identifier \"$identifier\" and anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = \"$team\""
  if codesign --verify --strict -R "$requirement" "$bundle" >/dev/null 2>&1; then
    pass "signed as $identifier with a Developer ID of team $team"
  else
    fail "not signed as $identifier by team $team"
  fi
  details="$(codesign -dvv "$bundle" 2>&1)"
  if echo "$details" | grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([a-z,-]*runtime[a-z,-]*\)'; then
    pass "hardened runtime is on"
  else
    fail "hardened runtime is off"
  fi
  if entitlements="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)"; then
    if [ -z "$entitlements" ] || ! echo "$entitlements" | grep -q '<key>'; then
      pass "asks for no entitlements"
    else
      fail "has entitlements (published releases have none):"
      echo "$entitlements" | show
    fi
  else
    fail "entitlements cannot be read"
  fi
  if [ $devtools = yes ] && libraries="$(otool -L "$binary" 2>/dev/null)"; then
    libraries="$(echo "$libraries" | awk '/^\t/ {print $1}' | sort -u)"
    echo "      Linked libraries and frameworks:"
    echo "$libraries" | show
    others="$(echo "$libraries" | grep -Ev '^(/System/Library/|/usr/lib/)')"
    if [ -n "$libraries" ] && [ -z "$others" ]; then
      pass "links only to parts of macOS"
    else
      fail "links to something that is not part of macOS"
    fi
  else
    skip "linked libraries not listed: otool needs Apple's Command Line Tools"
  fi
}
check_bundle "$app" com.joshuabascos.sidemic.mac
check_bundle "$driver" com.joshuabascos.sidemic.driver

finish
