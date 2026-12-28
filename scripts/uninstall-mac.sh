#!/usr/bin/env bash
# Remove the SideMic app and audio driver, then restart Core Audio. Sound stops for a moment.
# Your pairing stays in your Keychain.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "uninstall-mac: run with sudo: sudo $0" >&2
  exit 1
fi

rm -rf "/Applications/SideMic.app" "/Library/Audio/Plug-Ins/HAL/SideMic.driver"
killall coreaudiod || true
echo "SideMic is removed. If it is still in the menu bar, choose Quit."
