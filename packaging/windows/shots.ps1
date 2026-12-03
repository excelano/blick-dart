# The Microsoft Store screenshots of Blick, as recipes.
#
# `take-shots.ps1` beside this takes a set given the recipes for it, and
# `screenshot.ps1` under that is the driver; both are the same in every
# repository with a window to photograph. This file is Blick's part: which
# build, which frames, and what happens in the window before each shutter.
# `shots-winstore` runs it, and running it by hand on the Windows machine is
# the same command:
#
#     powershell -ExecutionPolicy Bypass -File packaging\windows\shots.ps1
#
# WHAT THE SET SHOWS
#
# The made-up workday Blick shows with BLICK_DEMO=1, so the frames hold no
# one's real mail. Its meetings are placed relative to the moment the set is
# taken, and how many still fall later today depends on the hour, so the rows
# under Later today move; every action below presses a control that stays
# where it is: the next meeting's card and the header.
#
# The coordinates are measured from the frame's top-left corner at the size
# declared here, off a reference frame. Retake the reference when the window
# changes:
#
#     powershell -ExecutionPolicy Bypass -File packaging\windows\shots.ps1 -Reference
#
# Author: David M. Anderson
# Built with AI assistance (Claude, Anthropic)

[CmdletBinding()]
param(
    [switch] $Reference,
    [string] $OutDir,
    [ValidateSet('en')]
    [string] $Lang = 'en'
)

$ErrorActionPreference = 'Stop'

. "$PSScriptRoot\take-shots.ps1"

$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path

# --- the configuration ------------------------------------------------------

$WIDTH = 1366
$HEIGHT = 768

# The release build shots-winstore makes before it runs this.
$EXE = Join-Path $root 'app\build\windows\x64\runner\Release\blick-desktop.exe'
$PROCESS = 'blick-desktop'

if (-not $OutDir) { $OutDir = Join-Path $root 'dist\screenshots' }

# Blick's own preferences on this machine. Settings chosen there would show in
# the frames, so they are moved aside for the set and put back after it,
# whatever happens in between.
$DATA = Join-Path $env:APPDATA 'Excelano\Blick'
$ASIDE = "$DATA.aside"

# The controls, each "X,Y" in the frame.
$NEXT_MEETING = '230,150'      # the next meeting's card, top left
$PRESENCE = '206,60'           # the presence dot beside the account name
$NEW_MESSAGE = '1218,58'       # the new email or chat button, top right

# --- the shots --------------------------------------------------------------

function Get-Shots {
    # The day at a glance: the next meeting, later today, chats and mail.
    Shot '01-summary' @()

    # The next meeting opened beside the summary, with its RSVP and conflict.
    Shot '02-a-meeting' @("click $NEXT_MEETING")

    # Presence and Out of Office.
    Shot '03-presence' @("click $PRESENCE")

    # A new email or Teams chat.
    Shot '04-new-message' @("click $NEW_MESSAGE")
}

if (Test-Path $ASIDE) {
    Refuse "$ASIDE is left from an earlier set; put it back as $DATA by hand first"
}
$moved = Test-Path $DATA
if ($moved) { Move-Item $DATA $ASIDE }
$env:BLICK_DEMO = '1'
try {
    Take-Shots -Launch @('exe', $EXE) -Process $PROCESS `
        -Width $WIDTH -Height $HEIGHT -OutDir $OutDir -Lang $Lang -Reference:$Reference
} finally {
    Get-Process $PROCESS -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 1
    if (Test-Path $DATA) { Remove-Item -Recurse -Force $DATA }
    if ($moved) { Move-Item $ASIDE $DATA }
}
