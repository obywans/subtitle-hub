# VLC extension

Works with VLC 3.0.x. VLC 4 is not tested.

## Install

**Windows (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
```

The script copies one file to `%APPDATA%\vlc\lua\extensions`. It is not tested on Windows yet. Read it first: `scripts/install.ps1`.

**Manual:**

1. Open the VLC extensions folder.
   - macOS: `~/Library/Application Support/org.videolan.vlc/lua/extensions/`
   - Windows: `%APPDATA%\vlc\lua\extensions\`
   - Linux: `~/.local/share/vlc/lua/extensions/`
2. Copy `extensions/vlc/subtitle-hub.lua` there. Create the folders if they do not exist.
3. Restart VLC. Open the menu View, then Subtitle Hub.
4. In the field "Site", set the address of your published web app.

## Use

1. Play a local video.
2. Open View, then Subtitle Hub. Check the languages.
3. Click **Open in Subtitle Hub**. The browser opens with the video name and hash.
4. In the web app: open Find subtitles, enter your OpenSubtitles key once, pick a result, click **Save next to the video**. Choose the video folder once. The app translates first if the subtitle has another language than the one you chose.
4b. To translate a subtitle that you already have (for example `Movie.en.srt` next to the video): in the app, click **Translate the subtitle next to the video**. The app reads the folder you picked, translates the English file to the language in "Translate to", and saves `Movie.es.srt`. No key needed. If it finds no file, it opens a file picker in that folder.
5. Back in VLC, click **Load subtitle**. The extension looks for `<video name>.<language>.srt` (also ass, ssa, vtt, sub) in the video folder, then in the Downloads folder. To load another file, type its full path in the box "Subtitle file or folder" (a file path loads that file; a folder path searches that folder only).

The extension also sends the name of the video folder (`dir`). If you pick another folder, the app asks before it saves. The saved file is named `<video name>.<language>.srt`. The app asks before it replaces a file.

## How it works

| Step | Where |
|---|---|
| Read video, compute hash | VLC (Lua) |
| Search, download, translate, edit | Web app |
| Save next to the video | Web app (File System Access API, Chromium browsers) |
| Load into the player | VLC (Lua, `vlc.input.add_subtitle`) |

Why the browser does the search: in VLC 3, `vlc.stream` can only send a GET request without headers. The OpenSubtitles.com API needs an HTTPS request with an `Api-Key` header and a POST for downloads. A custom client over raw sockets does not speak HTTPS. The hand-off avoids both limits.

The button **Open video folder** shows the video in your file manager.

## Limits

- Tested: VLC 3.0.24 on macOS finds and scans the file without a Lua error (VLC log, 2026-11-28). The helper functions have tests (`npm run test:lua`).
- Not tested: the dialog, `os.execute` (open the browser) and `add_subtitle` inside a VLC window. Test them by hand.
- The hash needs a local file of at least 128 KiB. Streams get no hash. The search uses the name.
- In Firefox and Safari the app cannot write to the video folder. It downloads the file. Move it next to the video yourself.
- VLC 3 has no file picker for extensions. You type the path. A path copied from Windows Explorer ("Copy as path") works with quotes.
- The extension does not refresh by itself. Click the load button after saving.
- VLC 4 changes Lua extensions. Check before you rely on it.
