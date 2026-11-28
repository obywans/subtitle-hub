# Installs or updates the SubtitleHub extension for VLC 3 on Windows.
# It closes VLC if it is open (VLC reads extensions only at start), installs, and opens VLC again.
# Run in PowerShell:
#   irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
# To install without closing and opening VLC, set  $env:SUBTITLEHUB_NO_RESTART = "1"  first.
$ErrorActionPreference = "Stop"
$url = "https://raw.githubusercontent.com/obywans/subtitle-hub/main/extensions/vlc/subtitle-hub.lua"
$restart = -not $env:SUBTITLEHUB_NO_RESTART

# 1. Close VLC if it is running. Remember where it is, to open it again.
$vlcPath = $null
$running = Get-Process vlc -ErrorAction SilentlyContinue
if ($running) {
  $vlcPath = ($running | Select-Object -First 1).Path
  if ($restart) {
    Write-Host "Closing VLC..."
    $running | ForEach-Object { [void]$_.CloseMainWindow() }
    Start-Sleep -Seconds 3
    Get-Process vlc -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Seconds 1
  } else {
    Write-Host "VLC is open. Close it and open it again to use the new version."
  }
}

# 2. Download and install.
$targets = @((Join-Path $env:APPDATA "vlc\lua\extensions"))
# VLC from the Microsoft Store keeps its data in another folder (path not verified).
Get-ChildItem (Join-Path $env:LOCALAPPDATA "Packages") -Filter "VideoLAN.VLC*" -ErrorAction SilentlyContinue | ForEach-Object {
  $targets += (Join-Path $_.FullName "LocalCache\Roaming\vlc\lua\extensions")
}
$tmp = Join-Path $env:TEMP "subtitle-hub.lua"
Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing
$version = (Select-String -Path $tmp -Pattern 'local VERSION = "([^"]+)"').Matches[0].Groups[1].Value
foreach ($dir in $targets) {
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  Copy-Item $tmp (Join-Path $dir "subtitle-hub.lua") -Force
  Write-Host "Installed version $version in: $dir"
}
Remove-Item $tmp -Force
if (Get-Command curl.exe -ErrorAction SilentlyContinue) { Write-Host "curl.exe: found" } else { Write-Host "curl.exe: NOT FOUND. OpenSubtitles.com needs it." }

# 3. Open VLC again if it was open.
if ($vlcPath -and $restart) {
  Start-Process $vlcPath
  Write-Host "VLC is open again. Use the menu View > SubtitleHub."
} else {
  Write-Host "Open VLC and use the menu View > SubtitleHub."
}
Write-Host "The window shows 'SubtitleHub V$version' at the bottom."
