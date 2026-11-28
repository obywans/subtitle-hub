# Installs the Subtitle Hub extension for VLC 3 on Windows.
# Run in PowerShell:
#   irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
$ErrorActionPreference = "Stop"
$url = "https://raw.githubusercontent.com/obywans/subtitle-hub/main/extensions/vlc/subtitle-hub.lua"
$dir = Join-Path $env:APPDATA "vlc\lua\extensions"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$dest = Join-Path $dir "subtitle-hub.lua"
Invoke-WebRequest -Uri $url -OutFile $dest -UseBasicParsing
Write-Host "Installed: $dest"
Write-Host "Restart VLC. Open the menu View, then Subtitle Hub."
