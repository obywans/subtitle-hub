# Subtitle sources

The VLC extension shows one list from several sources. Each result starts with a source code. Turn sources on or off in Settings.

| Code | Source | Account | Covers |
|---|---|---|---|
| `OS` | OpenSubtitles.com | None (project key). Your login raises the quota. | Movies and series. Search by hash or name. |
| `GD` | Gestdown (Addic7ed) | None | TV series. Needs title, season and episode. |
| `YT` | YTS-Subs (yts-subs.com, YIFY) | None | Movies. Search by title. |

## Check of 14 candidate sites (2026-11-28)

Each site got real requests from a macOS computer, with the honest user agent `SubtitleHub` (we never pretend to be a browser or another application). "Key" means the service refuses a request without an API key or account.

| Site | Result | Added |
|---|---|---|
| OpenSubtitles.com | REST API. Works with a key. The project key allows anonymous use. | Yes (`OS`) |
| Addic7ed | Site needs scraping and a Referer. Gestdown offers its subtitles through a public API without key. | Yes, through Gestdown (`GD`) |
| YTS-Subs / YIFY Subtitles | HTML pages and ZIP files, no key, no login. `robots.txt` allows it. Tested: search and download. | Yes (`YT`) |
| SubDL | "Not Authorized" without a key. Its `robots.txt` blocks `.zip`. | No: key |
| SubSource | API answers "API key required". | No: key |
| opensubtitles.org (old site and API) | Anti-bot page or "401 Unauthorized". Needs an application name registered with them. | No |
| Podnapisi | The server did not accept a connection from the test computer. Not verified. | No |
| Subdivx | HTTP 403 (anti-bot). | No |
| iSubtitles | `robots.txt` forbids `/download/`. | No: against its rules |
| Subtitle Cat | Search returns mostly video transcripts, not movie subtitles. Not useful for the player. | No |
| TVsubtitles.net | Site answers, but the search form was not found by our test (HTTP 404). Not analyzed further. | Not yet |
| TVsubs.net | Answers. Not analyzed. | Not yet |
| MovieSubtitles.org | Answers. Not analyzed. | Not yet |
| MovieSubtitles.net | No connection from the test computer. | No |

Language names: for Gestdown only English and Spanish are confirmed. For YTS-Subs the names come from a real movie page (English, Spanish, French, German, Italian, Portuguese, Brazilian Portuguese, Romanian, Russian, Dutch, Polish, Turkish, Arabic, Chinese, Korean, Swedish, Greek, Hebrew, Hungarian, Czech, Bulgarian appear there or in the usual lists).

## Needs on your computer

- `curl`: all sources.
- `unzip` (macOS and Linux) or `tar` (Windows 10 and later): YTS-Subs, because its files are ZIP. macOS has `unzip`. Some Linux systems do not: install it. The Windows `tar` path is not tested.

## How YTS-Subs works here

The extension looks for the movie by title on yts-subs.com, picks the one whose title is the same (or the first), lists the subtitles in your languages, and downloads the ZIP from the site's own host. It checks the address before it runs `curl`. It does not use any hidden or private interface: it reads the same public pages as a browser.

## Add a source

1. Write a search function that returns results with `provider`, `lang`, `release`, `downloads` and what the download needs.
2. Write a download function that saves one subtitle file.
3. Register both in `SH.search_all` and `SH.download` in `extensions/vlc/subtitle-hub.lua`.
4. Add a test with a fake `runner`, a real call in `extensions/vlc/live_test.lua`, and a line in `extensions/vlc/health_check.lua`.

Rules: no scraping against a site's terms or `robots.txt`, no tricks around limits or login, no copy of another application's user agent. Check the terms of each service before you add it. The web app cannot call Gestdown or YTS-Subs: the services send no CORS header.
