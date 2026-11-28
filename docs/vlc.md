# VLC extension

Works with VLC 3.0.x. VLC 4 is not tested. Version shown at the bottom of the window.

It does what VLSub does: search by video hash or by name, pick a result, download, and the subtitle loads in VLC. No web page is needed for that.

## Install

**Windows (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
```

The script copies one file to `%APPDATA%\vlc\lua\extensions`. Read it first: `scripts/install.ps1`.

**Manual:** copy `extensions/vlc/subtitle-hub.lua` to the extensions folder, then restart VLC.

- Windows: `%APPDATA%\vlc\lua\extensions\`
- macOS: `~/Library/Application Support/org.videolan.vlc/lua/extensions/`
- Linux: `~/.local/share/vlc/lua/extensions/`

The extension needs `curl`. Windows 10 and 11 have `curl.exe` in System32. To check, run `curl.exe --version` in PowerShell.

## Use

1. Play a local video.
2. Open the menu View, then Subtitle Hub.
3. Choose the language. Click **Search by hash** (exact match for this file) or **Search by name** (title, season and episode are filled from the file name).
4. Pick a result in the list. A star means an exact hash match.
5. Click **Download selected**. The file is saved next to the video as `<video>.<language>.srt` and loads at once. An existing file is never replaced: the new one gets a number (`.2.srt`).

More buttons:

- **Load subtitle:** loads `<video>.<language>.srt` from the video folder, then from Downloads. Type a full path in "Subtitle file or folder" to load another file or search another folder.
- **Open video folder:** shows the video in your file manager.
- **Translate in Subtitle Hub:** opens the web app with the video data. The app translates on your device (English to Spanish, for example) and saves the result next to the video. Then click **Load subtitle**.

## How it works

| Step | How |
|---|---|
| Hash of the video | Lua reads the first and last 64 KiB |
| API calls (search, download) | `curl` over HTTPS to api.opensubtitles.com, with the API key |
| Load into the player | `vlc.input.add_subtitle` |

Why `curl`: VLC 3 Lua cannot send an HTTPS request with headers. Plain HTTP works only with a special `User-Agent` that belongs to another extension, and this project does not copy it.

## API key and quota

The file holds a public API key of the project owner. It allows anonymous use. All users share its daily quota. When the quota ends, the status line shows the renewal time. Anyone can use a personal key: add a line `apikey=YOUR_KEY` to `subtitle-hub.conf` in the VLC user data folder (the same folder that holds the extension settings). The key in a public file can be copied. The owner accepted this risk.

## Limits

- Tested: the helper functions and the dialog logic (`npm run test:lua`), and a real search and download on macOS with `curl` (`extensions/vlc/live_test.lua`). VLC 3.0.24 on macOS loads the file without a Lua error.
- Not tested: the dialog inside a real VLC window, and everything on Windows and Linux.
- The hash needs a local file of at least 128 KiB. Streams get no hash. Use the search by name.
- On Windows, `curl` may flash a console window.
- VLC 3 has no file picker for extensions: type paths.
- A path with non-English characters can fail on Windows. The extension then tries the VLC user data folder.
