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

header_y=220
presence_x=205
agenda_x=870
settings_x=995
card_menu=(958 551)
resolve_conflict=(670 557)
conflict_done=(828 1887)

adb shell pm clear "$package" >/dev/null
adb shell setprop debug.blick.demo 1
trap 'adb shell setprop debug.blick.demo 0' EXIT
adb shell monkey -p "$package" 1 >/dev/null 2>&1
sleep 9

shoot 1-summary 1

tap "${card_menu[@]}"
shoot 2-meeting-menu 2

tap "${resolve_conflict[@]}"
shoot 3-overlapping 2
tap "${conflict_done[@]}"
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
