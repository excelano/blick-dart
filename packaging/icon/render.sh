#!/usr/bin/env bash
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
icons="$here/../../app/linux/icons"
tray="$here/../../app/assets/tray"

mkdir -p "$icons" "$tray"
sed 's|<rect width="1024" height="1024" fill="url(#ground)"/>|<rect width="1024" height="1024" rx="229" fill="url(#ground)"/>|' \
  "$here/blick.svg" > "$icons/com.excelano.blick.svg"
grep -q 'rx="229"' "$icons/com.excelano.blick.svg"
rsvg-convert -w 256 -h 256 "$icons/com.excelano.blick.svg" -o "$icons/com.excelano.blick.png"
rsvg-convert -w 64 -h 64 "$icons/com.excelano.blick.svg" -o "$tray/blick.png"
