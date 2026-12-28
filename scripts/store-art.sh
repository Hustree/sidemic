#!/usr/bin/env bash
# Renders design/store/index.html into the App Store screenshots (two sizes), header and search image.
# Output: build/store-shots/final. Needs playwright-cli and ImageMagick.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
out="$root/build/store-shots/final"
work="$(mktemp -d)"
python3 -m http.server 8792 --bind 127.0.0.1 -d "$root/design" >/dev/null 2>&1 &
server=$!
trap 'kill $server; wait $server 2>/dev/null || true; cd /; playwright-cli -s=art close >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
mkdir -p "$out/large" "$out/medium"
cd "$work"
sleep 1
playwright-cli -s=art open about:blank >/dev/null
render() { # page, width, height, output
  playwright-cli -s=art resize "$2" "$3" >/dev/null
  playwright-cli -s=art goto "http://127.0.0.1:8792/store/index.html?n=$1" >/dev/null
  playwright-cli -s=art eval "async () => { await Promise.all([...document.images].map(i => i.decode())); await document.fonts.ready }" >/dev/null
  playwright-cli -s=art screenshot --filename=shot.png >/dev/null
  magick shot.png -alpha off -define png:color-type=2 "$4"
}
for n in 1 2 3 4 5 6; do
  render "$n" 1320 2868 "$out/large/$n.png"
  magick "$out/large/$n.png" -resize '1206x2622!' "$out/medium/$n.png"
done
render header 3840 1646 "$out/header.png"
render search 3840 2560 "$out/search.png"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$out"/*.png "$out"/*/*.png | paste - - - -
