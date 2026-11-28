# VLC extension

Works with VLC 3.0.x. VLC 4 is not tested. Version shown at the bottom of the window.

It does what VLSub OpenSubtitles.com does, with more than one source in the same list: search by video hash (it falls back to the name) or by name, pick a result, download, and the subtitle loads in VLC. No web page is needed for that.

Sources: OpenSubtitles.com, Gestdown (Addic7ed, TV series, no account), YTS-Subs (movies, no account) and The Subtitle DB (movies and TV, no account, 43 languages). See [SOURCES.md](SOURCES.md).

## Install

**Windows 10/11 (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
```

**macOS and Linux (Terminal):**

```bash
curl -fsSL https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.sh | sh
```

Each script **closes VLC if it is open**, copies one file, prints the folder and the version, checks for `curl`, and **opens VLC again** (only if it was open). VLC reads extensions only when it starts, so it must restart. Windows: VLC gets 3 seconds to close, then it is stopped, so save your work first. The video that was playing is not reopened. To install without closing and opening VLC: set `$env:SUBTITLEHUB_NO_RESTART = "1"` (Windows) or run `SUBTITLEHUB_NO_RESTART=1 sh install.sh` (macOS and Linux). Read the scripts first: `scripts/install.ps1`, `scripts/install.sh`.

Where to find it in VLC:

- **macOS:** menu bar, **VLC, then Extensions** (in Spanish: VLC, Extensiones).
- **Windows and Linux:** menu **View, then SubtitleHub**.

The window shows "SubtitleHub v..." at the bottom. Check that the version matches the release.

**Manual install:** copy `extensions/vlc/subtitle-hub.lua` to the folder below and restart VLC.

- Windows: `%APPDATA%\vlc\lua\extensions\`
- macOS: `~/Library/Application Support/org.videolan.vlc/lua/extensions/`
- Linux: `~/.local/share/vlc/lua/extensions/`

`curl` is needed only for OpenSubtitles.com (see "Console windows on Windows"). Windows 10 and 11 have `curl.exe` in System32. To check, run `curl.exe --version` in PowerShell. Windows 10 and 11 have `curl.exe` in System32. To check, run `curl.exe --version` in PowerShell.

## Interface language

Settings, "Interface language": Auto, English, Español or Română. Auto follows the system language when VLC passes it (macOS and Linux). On Windows it may stay English: choose the language once in Settings. Names of buttons and messages are translated. A few messages from the services (for example a quota message) stay in English. The web app has the same three languages (Settings tab).

## Skin

Settings, "Skin": **Obi-Wan Kenobi** (default, the dedication skin), **Star Wars** or **Classic**. In the Obi-Wan skin the status line ends successes with "The Force will be with you. Always.", starts errors with "I have a bad feeling about this.", says "These aren't the droids you're looking for." when there is no result, the update window opens with "Hello there!", and the bottom line is the dedication to the master. The Star Wars skin uses lines such as "May the Force be with you." and "A new hope!". Classic shows plain messages. The lines are translated to Spanish and Romanian. A VLC window cannot change its colors, so the skin changes only the wording. The web app also changes the whole look.

## Console windows on Windows

On Windows, every program that a VLC extension starts (cmd, curl) opens a black console window for a moment. Lua cannot hide it. So the extension starts programs only when there is no other way:

| Action | Console window |
|---|---|
| Open the extension, check for a new version, update | No (VLC makes the request) |
| Search and download from Gestdown, YTS-Subs (the ZIP is unpacked by the extension itself) and The Subtitle DB | No |
| GuessIt (title, season, episode from the file name) | No |
| Search or download from OpenSubtitles.com | **Yes, one short window per search and per download.** The service needs a header with the key (and a POST to download). VLC cannot send that by itself. |
| Buttons "Translate in SubtitleHub" and "Open video folder" | Yes, one window per click |

To have no console window at all: Settings, "Source: OpenSubtitles.com", No. Then only Gestdown (series), YTS-Subs (movies) and The Subtitle DB (both) are used.

## Updates

Each time you open the extension, it asks GitHub for the latest release (one request, 5 seconds at most). If a newer one exists, a window **"SubtitleHub update"** opens with two buttons:

- **Update and restart VLC:** installs the new file and then closes VLC and opens it again, so the new version is ready at once. VLC closes without asking: save your work. (Windows and Linux restart not tested yet. macOS command written, not run on a live VLC.)
- **Update now:** downloads the new file, checks it (it compiles, it has the same version as the release), keeps a backup (`subtitle-hub.lua.bak`) and replaces the old file in the folder where VLC loaded it (so it also works for a Store VLC or another folder). Then close the window and open SubtitleHub again. Restart VLC if it still shows the old version.
- **Later:** opens the normal window.

Nothing is installed without your click. To turn the check off: Settings, "Check for updates at start", No. If the update fails (for example VLC is installed for all users and the folder is read-only), the window says why. Use the install command in that case.

The update trusts the GitHub account that publishes the releases (`obywans/subtitle-hub`). Read the source if you want to be sure: it is one file.

## Use

1. Play a local video.
2. Open the extension (see "Where to find it in VLC").
3. Choose up to three languages (the first has priority; the system language is the first choice on a new install). Click **Search by hash** (exact match for this file) or **Search by name** (title, season and episode are filled from the file name).
4. Pick a result in the list. It shows the source (OS or GD) and marks: `*` exact hash match, `T` trusted, `HD`, `HI` hearing impaired, `AI` or `MT` machine translated, download count and rating. If the hash finds nothing, the extension searches by name. **Search by name** asks GuessIt (an OpenSubtitles tool) for title, season and episode when you did not edit them.
5. Click **Download selected**. The file is saved next to the video as `<video>.<language>.srt` and loads at once. An existing file is never replaced: the new one gets a number (`.2.srt`).

**Settings** (button in the window): your OpenSubtitles.com user and password (optional, raises the quota), your own API key (optional), download behavior ("Save and load", "Load only", "Save only"), language code in the file name, remove tags, and which sources to use. The password is stored as plain text in `subtitle-hub.conf` (private file on macOS and Linux).

More buttons:

- **Load subtitle:** loads `<video>.<language>.srt` from the video folder, then from Downloads. Type a full path in "Subtitle file or folder" to load another file or search another folder.
- **Open video folder:** shows the video in your file manager.
- **Translate in SubtitleHub:** opens the web app with the video data (name, language, folder, and the subtitle file that sits next to the video). The page shows three steps: (1) click **Find the subtitle next to the video**: the browser asks once to see the video folder, and the page reads the subtitle (English first) by itself; (2) it translates on your device to the language in "Translate to" (set it in the extension window; if empty, the page asks); (3) click **Save next to the video**: the file is saved as `<video>.<language>.srt`. Then click **Load subtitle** in VLC. In Chrome, Edge and Brave all of this works inside the page. In a browser without folder access (Firefox, Safari) the button opens a file picker and the file is downloaded with the right name: move it next to the video.

  **Do not open the .srt with a double click in the file manager.** Windows then asks "Select an app to open this file": that is normal and not the way to upload it. The button **Open video folder** is only for looking at the folder.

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

- Tested on macOS with VLC 3.0.24 (real window): the dialog opens, search by name returns results, a download is saved next to the video as <video>.<lang>.srt, and VLC loads it. Also tested: helper functions and dialog logic (`npm run test:lua`), and a real API call (`extensions/vlc/live_test.lua`).
- Not tested: search by hash inside the window (the hash function is tested), and everything on Windows and Linux.
- The hash needs a local file of at least 128 KiB. Streams get no hash. Use the search by name.
- On Windows, `curl` may flash a console window.
- VLC 3 has no file picker for extensions: type paths.
- A path with non-English characters can fail on Windows. The extension then tries the VLC user data folder.
