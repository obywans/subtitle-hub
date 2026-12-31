# Changelog

Versions follow Semantic Versioning. To release: update the version in `package.json`, move the notes below, then push a tag `vX.Y.Z`. The release workflow packs the VLC extension.

## Unreleased (web app only, 2026-12-31)

- The page fits the width of a phone. The list of translation engines was wider than the screen.
- The page no longer moves sideways during the entrance animation.
- The first line plays its entrance animation once, not each time you change the tab.
- Screen readers find the main area and the tabs of the page.
- The VLC extension does not change, so there is no new version.

## 0.13.7 (2026-12-22)

- No change in behavior. The VLC extension differs from 0.13.6 only in its version number.
- Documentation: added The Subtitle DB to the README, completed the Spanish README and removed a duplicate sentence in the VLC guide.
- Tests now check the version in `package-lock.json` and both READMEs.

## 0.13.6 (2026-12-22)

- Corrected the VLC extension version used by the self-update check. Version 0.13.5 changed `package.json` but left the extension at 0.13.4, so the updater correctly rejected the downloaded file.
- Added a regression test that fails when `package.json` and the VLC extension declare different versions.

## 0.13.5 (2026-12-22)

- Sync lockfile with current dependency resolutions. The app and the VLC extension do not change, except for the version number.

## 0.13.4 (2026-12-15)

- Dependency update: fflate 0.8.4, vite 8.4.4 (patch releases). npm audit: 0 vulnerabilities. The app and the VLC extension do not change, except for the version number.

## 0.13.3 (2026-12-15)

- README and README.es: a section "In plain words" for people without technical knowledge, with a screenshot of the web app. The app and the VLC extension do not change, except for the version number.

## 0.13.2 (2026-12-15)

- Version and date update (2026-12-15). The app and the VLC extension do not change, except for the version number.

## 0.13.1 (2026-12-14)

- README: current version, an accurate status of the source sweep, and a contact line. The app and the VLC extension do not change, except for the version number.

## 0.13.0

- **New source: The Subtitle DB** (thesubtitledb.org, code `TS`). Movies and series, 43 languages (Romanian included), no account, no key. The extension searches by title (and season and episode) and downloads the SRT. No search by video hash. The site allows 1,000 downloads an hour without a key. Turn it off in Settings, "Source: The Subtitle DB".
- Checked: real search and download with curl (macOS), and the download redirect in real VLC 3.0.24. Not checked inside the VLC dialog and on Windows and Linux.
- A judgment call, open to veto: the site holds subtitles from third parties. It has a public API and a "Report a rights issue" page. If its owners object, we remove the source.

## 0.12.1

- Third source sweep: the last 11 sites tested with real requests (docs/SOURCES.md). New best candidate: thesubtitledb.org (free API, no key, 43 languages with Romanian), to be added next. Four sites are not sources (changed owner or purpose).
- No change to the web app or the VLC extension (version number only).

## 0.12.0

- **VLC extension, Settings:** new button "Test login" (checks the OpenSubtitles.com user and password and says if they are valid) and new button "Check for updates now" (says if you have the latest version, or opens the update window).
- **VLC extension, main window:** the "Site" field is gone. The "Translate in SubtitleHub" button always opens the project web app.
- **Skin:** in the Obi-Wan and Star Wars skins the title line is gold and the dedication is blue. VLC lets an extension change only text and colors of labels, so the skin cannot be more than that.
- Texts in English, Spanish and Romanian.
- Known: on Windows the OpenSubtitles.com search and download still open one short console window, because the service needs a header that VLC cannot send (tested: the key in the address gives 403).

## 0.11.2

- **Community:** issue forms (bug report, propose a source), pull request template, a "Where to help" section in CONTRIBUTING, GitHub Discussions on, topics on the repository.
- No change to the web app or the VLC extension (version number only).

## 0.11.1

- **Web, Obi-Wan skin:** name in capitals as two words (SUBTITLE HUB), gold diamonds around the dedication, tabs with an underline that grows from the center, gold corner frames on cards and the drop zone, thin saber progress bar, notices with an accent bar, parchment panels in the light theme, a saber loading screen, a footer ornament.
- Entrance animations play once at start and respect `prefers-reduced-motion`.
- No change to functions, translations, settings or the VLC extension (version number only).

## 0.11.0

- **A skin dedicated to the master, Obi-Wan Kenobi**, now the default (Settings, "Skin": Obi-Wan Kenobi, Star Wars or Classic).
- **Web:** night on Tatooine with two suns and dunes, serif titles in robe colors, a blue saber with a hilt under the header, a dedication line ("Dedicated to the master, Obi-Wan Kenobi") and a Jedi cream and brown "Light side" theme. Original CSS, no image, logo or font from the films.
- **Obi-Wan lines** in messages, in English, Spanish and Romanian: "The Force will be with you. Always.", "Hello there!", "Use the Force", "Your eyes can deceive you. Don't trust them.", "These aren't the droids you're looking for.", "I have a bad feeling about this."
- **VLC extension:** the same lines in the status line and the update window, and the dedication in the bottom line.
- Users who already chose Star Wars or Classic keep their choice.

## 0.10.0

- **Skins.** New setting "Skin" in the web app and in the VLC extension: **Star Wars** (default) or **Classic**.
- **Star Wars skin, web app:** an original design made only with CSS (space with stars, gold spaced titles, a lightsaber line under the header, saber colors for buttons, success and errors, a small opening line, and a "Light side" sand theme). Film lines replace plain messages: "May the Force be with you." (success, saved), "I have a bad feeling about this." (errors), "Patience you must have" (waiting), "Do or do not. There is no try" (working), "I sense a disturbance in the Force" (partial errors), "These aren't the droids you're looking for." (not found), "Hello there!" (no files). The favicon is a lightsaber drawn for this project.
- **Star Wars skin, VLC extension:** the same lines in the status line and the update window ("A new hope!").
- **Classic skin:** the plain look and wording, in both.
- The lines exist in English, Spanish and Romanian (tested: Spanish and Romanian have the same texts as English).
- No image, logo or font of the films is used. NOTICE.md says that the lines are quotes used as a tribute.

## 0.9.3

- A tribute to the master, Obi-Wan Kenobi, because the account is called `obywans`: a line at the bottom of the VLC extension window and of the web page (English, Spanish and Romanian), a "Dedication" section in the README, and a trademark notice in NOTICE.md. No Star Wars image or logo is used. The project is not affiliated with Lucasfilm or Disney.

## 0.9.2

- **Web page: the language to translate to is required.** No default and no "Do not translate". The Translate button stays off until a language is chosen. A new button "Only convert the format" converts without translating.
- **Engines have clear names:** "SubtitleHub translator — on your device, free, no limit", "Google Chrome translator — built into the browser, free" and "MyMemory — online, daily limit", each with a plain explanation under the list. The Chrome one says when the browser does not have it.
- **The VLC steps are now the last block of the page.** The main tool (drop zone, options, file list) comes first.
- The language set in the VLC extension (Translate to) is applied when the page opens. If the SubtitleHub translator does not have it (for example Romanian) and the browser has the Chrome translator, that engine is chosen. Otherwise a message asks the user to choose another engine.
- Explained in docs/translation.md why Google Translate itself is not used.

## 0.9.1

- **Translate from VLC without Explorer.** The web page opened by "Translate in SubtitleHub" has a main button "Find the subtitle next to the video". The browser asks once to see the video folder, then the page reads the subtitle by itself (English first, never a file already in the target language) and translates it. No more double click on the .srt in Explorer (Windows asks "Select an app to open this file" there). The extension passes the name of the subtitle file it sees next to the video.
- The choice of the file is tested (`pickSubtitleName` in the core and `SH.pick_sub` in the extension), including a similar name such as "Movie 2.en.srt", which is another movie.
- The folder-reading button is not tested in a real browser with a permission window (an automatic test cannot answer that window). The choice logic, the page and the fallback are tested.

## 0.9.0

- **Installers close and reopen VLC by themselves.** `install.ps1` (Windows) and `install.sh` (macOS, Linux) close VLC if it is open, install, and open VLC again (only if it was open). No more "close VLC and open it again". Opt out with `SUBTITLEHUB_NO_RESTART=1`.
- **Update window: new button "Update and restart VLC"** (install, then close and open VLC). "Update now" stays for those who prefer to restart later. The window is translated (English, Spanish, Romanian).
- The update replaces the extension file **in the folder where VLC really loaded it** (read from the running script), not only in the default folder. This helps with a Store VLC.
- Not tested on Windows and Linux: the restart of VLC and the new installers.

## 0.8.0

- **Web app: a clear path from VLC.** The page that "Translate in SubtitleHub" opens now shows three steps at the top of the Files tab. You choose or drop the .srt, it translates at once to the target language, and "Save next to the video" writes `<video>.<language>.srt` (in a Chromium browser into the video folder, otherwise as a download with that name). Before, it opened the Find subtitles tab, which asked for a key and had no clear place for your own file.
- **Interface languages: English, Spanish and Romanian**, in the VLC extension (Settings, "Interface language") and in the web app (Settings tab). Buttons, labels, messages and language names are translated.
- Test fixed to run in English whatever the system language is.

## 0.7.0

- **Windows: no more console windows for most actions.** The extension no longer starts `cmd` or `curl` for: the update check and update, GuessIt, Gestdown and YTS-Subs. VLC makes those requests itself. The ZIP files of YTS-Subs are unpacked by the extension in plain Lua (no `unzip`, no `tar`).
- OpenSubtitles.com still needs `curl` (header and POST): one short window per search and per download on Windows. It can be turned off in Settings.
- Fix: settings whose name has an underscore (`source_os`, `source_gd`, `source_yts`) were saved but never read. Turning a source off now works.
- Fix: Gestdown search tried only the first show name when VLC gets an HTTP 404 (no body). It now tries the next names.
- The update check waits one hour after a failed check (offline), because VLC's own request has no time limit.
- Checked in real VLC 3.0.24 with `io.popen` and `os.execute` disabled: update check, GuessIt, Gestdown search and download, YTS-Subs search and download (ZIP) all work without starting a program.

## 0.6.0

- Automatic update check. When the extension opens, it asks GitHub for the latest release. If it is newer, a window "SubtitleHub update" offers "Update now" (one click: download, checks, backup, replace) or "Later". Can be turned off in Settings.
- Checked in a real VLC window on macOS: an old copy shows the window, the button installs the release, a backup is kept.

## 0.5.2

- Name and version are shown as "SubtitleHub V0.5.2" in the VLC extension (menu, window, settings), the web app (title, header, footer), the installers and the documents. Web addresses and file names keep their form (`subtitle-hub`).

## 0.5.1

- Second source sweep: 40 more sites tested with real requests (docs/SOURCES.md). None added: most do not answer, block bots, or forbid the needed path in `robots.txt`. TVsubtitles.net rejected on purpose (its download link is built in JavaScript behind a countdown).
- List of sites left to analyze next week (docs/WEEKLY.md).
- No change to the extension code, only the version.

## 0.5.0

- New source: YTS-Subs (movies, no account, ZIP files unpacked with `unzip` or `tar`). Code `YT` in the list.
- Check of 14 candidate sites with real requests. Result in docs/SOURCES.md.

## 0.4.0

- Several sources in one list: OpenSubtitles.com and Gestdown (Addic7ed, TV series, no account). Each result shows its source. Sources can be turned off in Settings. See docs/SOURCES.md.

## 0.3.0

- Like the VLSub for OpenSubtitles.com page: three preferred languages with priority, system language on first run, quality marks (hash, trusted, HD, hearing impaired, AI, machine translated, rating), GuessIt for the name search, automatic name search when the hash finds nothing.
- Settings window: OpenSubtitles.com login (optional), own API key, download behavior, language code in the file name, remove tags.
- Not copied from that extension: IP geolocation (privacy) and self-update (risk).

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
