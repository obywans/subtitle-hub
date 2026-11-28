# Subtitle sources

The VLC extension shows one list from several sources. Each result starts with a source code: `OS` (OpenSubtitles.com), `GD` (Gestdown). Turn sources on or off in Settings.

Checked on 2026-11-28 with real requests from a macOS computer.

## In the extension

| Source | Account | Covers | Status |
|---|---|---|---|
| OpenSubtitles.com | Not needed (project key). Your login raises the quota. | Movies and series, search by hash or name | Works. Tested: search and download. |
| Gestdown (Addic7ed) | None | TV series only. Needs title, season and episode. | Works. Tested: search and download. Rate limit: "Too Many Requests" after a few calls, wait a minute. |

Language names for Gestdown: only English and Spanish are confirmed. The other names are the usual Addic7ed names and are not verified.

## Checked and not added

| Source | Why not |
|---|---|
| opensubtitles.org (old API) | Answers "401 Unauthorized" to the test user agent. It needs a registered application name and an account. |
| SubDL | Answers "Not Authorized" without a key. A free key needs a sign-up. Its files are ZIP, and VLC Lua cannot unzip. |
| Podnapisi | The server did not accept a connection from the test computer. Not verified. |
| YIFY Subtitles | Only HTML pages and ZIP files. It would need page scraping and unzip. Terms not checked. |
| Addic7ed (direct) | Needs scraping and a Referer header. Gestdown already offers its data through a public API. |

## Add a source

1. Write a search function that returns results with `provider`, `lang`, `release`, `downloads` and what the download needs.
2. Write a download function that saves one subtitle file.
3. Register both in `SH.search_all` and `SH.download` in `extensions/vlc/subtitle-hub.lua`.
4. Add a test with a fake `runner`, and a real call in `extensions/vlc/live_test.lua`.

Rules: no scraping against a site's terms, no tricks around limits or login, no copy of another application's user agent. Check the terms of each service before you add it. The web app cannot call Gestdown: the service sends no CORS header.
