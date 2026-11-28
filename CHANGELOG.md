# Changelog

Versions follow Semantic Versioning. To release: update the version in `package.json`, move the notes below, then push a tag `vX.Y.Z`. The release workflow packs the VLC extension.

## 0.2.1

- Fix: every button failed in real VLC (`get_value()` returns two values). Found by running the extension in VLC 3.0.24 on macOS.
- Dialog layout: buttons no longer overlap.
- Installers: `scripts/install.sh` (macOS and Linux). `scripts/install.ps1` also checks curl, prints the version and handles a Store VLC folder (not verified).
- Docs: where the menu is on each system.

## 0.2.0

- VLC extension rebuilt like VLSub: search by hash or name, result list, download and auto-load, all inside VLC. Uses curl and HTTPS. Title, season and episode filled from the file name. Never replaces an existing subtitle file.
- Project API key included (anonymous use). The web app uses it by default too.
- Web app and extension keep working together for translation.

## 0.1.2

- Web app: "Translate the subtitle next to the video" for local subtitles (no key). Version shown in the footer.
- VLC extension: button "Open video folder". Version shown in the dialog.
- Notice that opensubtitles.org accounts do not work with the .com API.

## 0.1.1

- VLC extension: "Load subtitle" also searches the Downloads folder and accepts a typed file or folder path.
- Web app: clear steps when no OpenSubtitles key is set.

## 0.1.0

- Subtitle engine: read, write and convert SRT, VTT, ASS, SSA, SUB (MicroDVD) and SBV. Validate, shift, re-sync, find and replace, split, merge, undo and redo.
- Web app: drag and drop, batch convert and translate, ZIP download, editor with preview, English and Spanish, light and dark theme.
- Translation: Bergamot (local, WebAssembly). Optional: Chrome built-in translator, MyMemory (online, quota, opt-in).
- Source: OpenSubtitles.com with the user's own API key (not tested against the live service).
- VLC 3 extension: hash, hand-off to the web app, load saved subtitle (not tested inside a real VLC window).
