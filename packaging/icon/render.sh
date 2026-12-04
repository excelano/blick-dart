#!/usr/bin/env bash
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
app="$here/../../app"
icons="$app/linux/icons"
tray="$app/assets/tray"
win="$here/../windows/assets"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

desktop() {
  local size=$1 inner radius
  inner=$(( size - 2 * ((size * 6 + 50) / 100) ))
  radius=$(( (inner * 22 + 50) / 100 ))
  rsvg-convert -w "$inner" -h "$inner" "$here/blick.svg" -o "$tmp/inner.png"
  magick "$tmp/inner.png" \
    \( -size "${inner}x${inner}" xc:none -fill white \
       -draw "roundrectangle 0,0 $((inner - 1)),$((inner - 1)) $radius,$radius" \) \
    -alpha set -compose DstIn -composite -compose Over \
    -background none -gravity center -extent "${size}x${size}" -define png:exclude-chunks=date,time "PNG32:$2"
}

placed() {
  desktop "$1" "$tmp/placed.png"
  magick "$tmp/placed.png" -background none -gravity center -extent "${2}x${3}" -define png:exclude-chunks=date,time "PNG32:$4"
}

mkdir -p "$icons" "$tray"
sed 's|<rect width="1024" height="1024" fill="url(#ground)"/>|<rect width="1024" height="1024" rx="229" fill="url(#ground)"/>|' \
  "$here/blick.svg" > "$icons/com.excelano.blick.svg"
grep -q 'rx="229"' "$icons/com.excelano.blick.svg"
rsvg-convert -w 256 -h 256 "$icons/com.excelano.blick.svg" -o "$icons/com.excelano.blick.png"
rsvg-convert -w 64 -h 64 "$icons/com.excelano.blick.svg" -o "$tray/blick.png"

for size in 16 24 32 48 64 256; do desktop $size "$tmp/ico-$size.png"; done
magick "$tmp"/ico-{16,24,32,48,64,256}.png "$app/windows/runner/resources/app_icon.ico"

rm -rf "$win"
mkdir -p "$win"
for scale in 100 125 150 200 400; do
  s() { echo $(( ($1 * scale + 50) / 100 )); }
  placed "$(s 44)" "$(s 44)" "$(s 44)" "$win/Square44x44Logo.scale-$scale.png"
  placed "$(s 100)" "$(s 150)" "$(s 150)" "$win/Square150x150Logo.scale-$scale.png"
  placed "$(s 100)" "$(s 310)" "$(s 150)" "$win/Wide310x150Logo.scale-$scale.png"
  placed "$(s 50)" "$(s 50)" "$(s 50)" "$win/StoreLogo.scale-$scale.png"
done
for size in 16 24 32 48 256; do
  for form in "" _altform-unplated _altform-lightunplated; do
    desktop "$size" "$win/Square44x44Logo.targetsize-$size$form.png"
  done
done

res="$app/android/app/src/main/res"
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  rsvg-convert -w "${pair#*:}" -h "${pair#*:}" "$here/blick.svg" -o "$res/mipmap-${pair%:*}/ic_launcher.png"
done
sed -e '/<rect width="1024" height="1024" fill="url(#ground)"\/>/d' \
    -e 's|<g transform="translate(0 40)">|<g transform="translate(512 512) scale(.68) translate(-512 -472)">|' \
  "$here/blick.svg" > "$tmp/foreground.svg"
grep -q 'scale(.68)' "$tmp/foreground.svg"
sed -e '/fill="url(#halo)"/d' -e 's/fill="[^"]*"/fill="#FFFFFF"/g' \
  "$tmp/foreground.svg" > "$tmp/monochrome.svg"
sed 's|scale(.68)|scale(1.08)|' "$tmp/monochrome.svg" > "$tmp/notification.svg"
mkdir -p "$res/drawable-nodpi"
rsvg-convert -w 432 -h 432 "$tmp/foreground.svg" -o "$res/drawable-nodpi/ic_launcher_foreground.png"
rsvg-convert -w 432 -h 432 "$tmp/monochrome.svg" -o "$res/drawable-nodpi/ic_launcher_monochrome.png"
rsvg-convert -w 96 -h 96 "$tmp/notification.svg" -o "$res/drawable-nodpi/ic_notification.png"
