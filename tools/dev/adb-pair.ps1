# Pairs this PC's adb with the phone over Wi-Fi (Wireless debugging), for when there is
# no USB data cable. It finds the phone's pairing address by itself; the person types the
# six-digit code into this window, so the code is never passed through anything else.
#
# Run it in a terminal the person can type into:
#   powershell -ExecutionPolicy Bypass -File tools\dev\adb-pair.ps1
# The phone's pairing box closes quickly, which is why the port is looked up right before
# pairing. Ports change every session. Once paired, adb reconnects by itself while
# Wireless debugging is on.

$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb -and $env:ANDROID_HOME) { $adb = Join-Path $env:ANDROID_HOME "platform-tools\adb.exe" }
if (-not $adb -or -not (Test-Path $adb)) { $adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" }
if (-not (Test-Path $adb)) { Write-Host "adb not found. Put it on PATH or set ANDROID_HOME."; return }

Write-Host ""
Write-Host "On the phone: Settings > System > Developer options > Wireless debugging (switch it on),"
Write-Host "then 'Pair device with pairing code'. Open that box now and leave it open."
Write-Host "Phone and PC must be on the same network. Waiting for the phone..."
$pairAt = $null
for ($i = 0; $i -lt 90 -and -not $pairAt; $i++) {
    $line = & $adb mdns services 2>$null | Where-Object { $_ -match '_adb-tls-pairing' } | Select-Object -First 1
    if ($line -match '(\d+\.\d+\.\d+\.\d+:\d+)') { $pairAt = $Matches[1] } else { Start-Sleep -Seconds 2 }
}
if (-not $pairAt) {
    Write-Host "The phone's pairing box never showed up on the network."
    Write-Host "Close it, open it again, and run this script again."
    return
}
Write-Host ""
Write-Host "Found the phone. Type the six-digit code it is showing right now."
& $adb pair $pairAt
Start-Sleep -Seconds 2
$line = & $adb mdns services 2>$null | Where-Object { $_ -match '_adb-tls-connect' } | Select-Object -First 1
if ($line -match '(\d+\.\d+\.\d+\.\d+:\d+)') { & $adb connect $Matches[1] | Out-Null }
Write-Host ""
Write-Host "Devices adb can see now:"
& $adb devices -l
Write-Host ""
Write-Host "Done. If the phone is listed as 'device', it is connected."
