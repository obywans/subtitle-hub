# Installs the Subtitle Hub extension for VLC 3 on Windows.
# Run in PowerShell:
#   irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
$ErrorActionPreference = "Stop"
$url = "https://raw.githubusercontent.com/obywans/subtitle-hub/main/extensions/vlc/subtitle-hub.lua"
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
if (Get-Command curl.exe -ErrorAction SilentlyContinue) { Write-Host "curl.exe: found" } else { Write-Host "curl.exe: NOT FOUND. The extension needs it." }
Write-Host "Close VLC completely, open it again, then use the menu View > Subtitle Hub."
Write-Host "The window shows 'Subtitle Hub v$version' at the bottom."
