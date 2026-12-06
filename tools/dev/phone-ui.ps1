# Drives the screen of the EMULATOR the way a person would: read what is on screen,
# tap by label, take a screenshot. Uses uiautomator dump and input tap over adb.
#
# Usage: powershell -ExecutionPolicy Bypass -File tools\dev\phone-ui.ps1 texts | tap "<label>" | shot <path.png>
#
# Emulator only. On the owner's real phone `texts` and `shot` would show his private
# texts and numbers, and taps on permission prompts or pairing approval are his to do.
# Check `adb devices` first, or set ANDROID_SERIAL to the emulator (emulator-5554).
param([string]$cmd, [string]$arg)

$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb -and $env:ANDROID_HOME) { $adb = Join-Path $env:ANDROID_HOME "platform-tools\adb.exe" }
if (-not $adb -or -not (Test-Path $adb)) { $adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" }
if (-not (Test-Path $adb)) { Write-Output "adb not found. Put it on PATH or set ANDROID_HOME."; exit 1 }

# Emulator only, and enforced: work out which device adb would talk to and refuse
# anything that is not an emulator.
if ($cmd -in 'texts', 'tap', 'shot') {
    $target = $env:ANDROID_SERIAL
    if (-not $target) {
        $attached = @(& $adb devices | Select-Object -Skip 1 | Where-Object { $_ -match '^\S+\s+\S+' } | ForEach-Object { ($_ -split '\s+')[0] })
        if ($attached.Count -ne 1) { Write-Output "Expected exactly one attached device, found $($attached.Count). Set ANDROID_SERIAL to the emulator."; exit 1 }
        $target = $attached[0]
        $env:ANDROID_SERIAL = $target
    }
    if ($target -notlike 'emulator-*') { Write-Output "Refused: '$target' is not an emulator. This tool reads and taps the screen, which on the real phone is the owner's to do."; exit 1 }
}

function Get-Nodes {
    & $adb shell uiautomator dump /sdcard/ui.xml 2>&1 | Out-Null
    $raw = (& $adb exec-out cat /sdcard/ui.xml) -join ''
    [xml]$doc = $raw
    $doc.SelectNodes('//node') | Where-Object { $_.text -or $_.'content-desc' }
}

switch ($cmd) {
    'texts' {
        Get-Nodes | ForEach-Object {
            $label = if ($_.text) { $_.text } else { "[desc] " + $_.'content-desc' }
            $label -replace "`n", ' / '
        }
    }
    'tap' {
        $n = Get-Nodes | Where-Object { $_.text -eq $arg -or $_.'content-desc' -eq $arg } | Select-Object -First 1
        if (-not $n) { Write-Output "NOT FOUND: $arg"; exit 1 }
        if ($n.bounds -match '\[(\d+),(\d+)\]\[(\d+),(\d+)\]') {
            $x = ([int]$Matches[1] + [int]$Matches[3]) / 2
            $y = ([int]$Matches[2] + [int]$Matches[4]) / 2
            & $adb shell input tap ([int]$x) ([int]$y)
            Write-Output "tapped '$arg' at $([int]$x),$([int]$y)"
        }
    }
    'shot' {
        & $adb shell screencap -p /sdcard/shot.png
        & $adb pull /sdcard/shot.png $arg 2>&1 | Out-Null
        Write-Output "saved $arg"
    }
    default {
        Write-Output 'usage: phone-ui.ps1 texts | tap "<label>" | shot <path.png>   (emulator only)'
        exit 2
    }
}
