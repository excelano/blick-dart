#!/usr/bin/env bash
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

set -euo pipefail

package=com.excelano.blick

: "${ADB:?shots.sh: ADB is not set; shots-play sets it}"
: "${SHOTS_OUT:?shots.sh: SHOTS_OUT is not set; shots-play sets it}"

adb() { $ADB "$@"; }
tap() { adb shell input tap "$1" "$2"; }
shoot() {
    sleep "$2"
    adb exec-out screencap -p >"$SHOTS_OUT/$1.png"
}
close() {
    tap 73 215
    sleep 1
}

phone() {
    local header_y=220 presence_x=205 agenda_x=870 settings_x=995

    shoot 1-summary 1

    tap 958 551
    shoot 2-meeting-menu 2

    tap 670 557
    shoot 3-overlapping 2
    tap 828 1887
    sleep 1

    tap "$agenda_x" "$header_y"
    shoot 4-agenda 2
    close

    tap "$presence_x" "$header_y"
    shoot 5-presence 2
    adb shell input keyevent 4
    sleep 1

    tap "$settings_x" "$header_y"
    shoot 6-settings 2
}

tablet() {
    local header_y=164

    adb shell wm user-rotation lock 1
    sleep 3

    tap 349 1428
    shoot 1-chat 2

    tap 978 320
    sleep 1
    tap 1112 324
    shoot 2-overlapping 2
    tap 1750 1263
    sleep 1

    tap 2399 "$header_y"
    shoot 3-agenda 2
    tap 205 159
    sleep 1

    tap 561 "$header_y"
    shoot 4-presence 2
    adb shell input keyevent 4
}

adb shell pm clear "$package" >/dev/null
adb shell setprop debug.blick.demo 1
trap 'adb shell setprop debug.blick.demo 0' EXIT
adb shell monkey -p "$package" 1 >/dev/null 2>&1
sleep 9

case "${SHOTS_DEVICE:-phone}" in
    phone) phone ;;
    tablet) tablet ;;
    *) echo "shots.sh: no recipe for SHOTS_DEVICE=$SHOTS_DEVICE" >&2; exit 1 ;;
esac
