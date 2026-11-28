# Subtitle sources

The VLC extension shows one list from several sources. Each result starts with a source code. Turn sources on or off in Settings.

| Code | Source | Account | Covers |
|---|---|---|---|
| `OS` | OpenSubtitles.com | None (project key). Your login raises the quota. | Movies and series. Search by hash or name. |
| `GD` | Gestdown (Addic7ed) | None | TV series. Needs title, season and episode. |
| `YT` | YTS-Subs (yts-subs.com, YIFY) | None | Movies. Search by title. |
| `TS` | The Subtitle DB (thesubtitledb.org) | None | Movies and series, 43 languages. Search by title (with season and episode). No hash. Limit: 1,000 downloads an hour. |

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

## Second sweep (2026-11-28, 40 more sites from two lists)

Same method: real requests, honest user agent, `robots.txt` read. "No connection" means the test computer got no answer at all (the site may be dead or may block this network).

| Result | Sites |
|---|---|
| No connection | podnapisi.net, subs4free.com / .net / .org, subtitleseeker.com / .in, subsmax.com, subtitleshub.net, subtitlesbox.com, subs.to, subtitulky.com, opensubtitles.pl, subtitles.cz, subs.is, moviesubtitles.net |
| `robots.txt` forbids everything | subs4free.com, subtitleseeker.com / .in, subsmax.com, subtitlesbox.com, subs4u.xyz, subs.ro |
| `robots.txt` forbids the download path | srtfiles.com (`/download/`), subsland.com (`/downloadsubtitles/`), subsunacs.net (`/get.php`, `/getzip.php`), isubtitles.org (`/download/`) |
| `robots.txt` forbids the search path | subf2m.co (`/subtitles/searchbytitle`) |
| Anti-bot page (HTTP 403) | titlovi.com, subtitrari.regielive.ro, subdivx.com |
| Server error (HTTP 522 or 525) | subtitles-on.net, subsland.com |
| Parked domain (a 1 KB page) | subtitledb.org, subtitles.com.br, subtitles.hr |
| Not a subtitle source for films and series | downsub.com (subtitles of online videos) |
| Works, but too small | subtitulamos.tv: the search answers in JSON without a key, but the catalog is small (no result for "breaking bad"). |
| **Rejected on purpose** | **tvsubtitles.net**: the search works, but the download page shows a countdown and builds the file name in JavaScript from split strings. Rebuilding that link is a way around a measure made against scripts. We do not do it. |
| Answers, `robots.txt` allows, and a **free API with no key** | **thesubtitledb.org** (2026-11-28, third sweep). Documented API at `api.thesubtitledb.org`: `/v1/by-title?q=…&lang=…` and `/v1/by-releasename` need no key, and `/get/{id}` downloads the file (1,000 downloads an hour without a key, lookups unlimited). Tested: "The Matrix" in Spanish and "Breaking Bad S01E01" in Romanian gave results, and one download gave a valid SRT. 43 languages, Romanian included. **Added in 0.13.0** (code `TS`). Real VLC 3.0.24 follows its download redirect. No search by video hash. |
| Works, but needs scraping or has no clear download | **subtitrari-noi.ro** (Romanian): pages are public, `robots.txt` allows, a detail page shows a direct ZIP link, but the search runs through an AJAX call that answered with a short page for "matrix". Not integrated: more analysis. **subs4free.info**, **subs4series.com**, **subtitles.gr** (Greek): `robots.txt` allows, search pages answer, but the download link is not in the page (it uses a script or a login modal). Not integrated. **tvsubs.net**, **moviesubtitles.org**: old sites, search answers (moviesubtitles.org gave HTTP 500 once), no `robots.txt`. Low value. **justsubtitles.com**: a Next.js site, no public search or download address found. |
| Not a source | **english-subtitles.org**: the domain now shows a football streaming site (title "90phut"). **opensubs.app**: an AI subtitle generator. **subdl.net**: now "SubDL AI"; the API still needs a key (see above). |

A judgment call, open to veto: YTS-Subs gives its ZIP address in a Base64 `data-link` attribute that the page script reads when you click. There is no countdown and no block, and its `robots.txt` allows everything, so we read it. If the owners of the site object, we remove the source.

## Needs on your computer

- `curl`: only for OpenSubtitles.com (header and POST). The other sources use VLC's own request, so no console window opens on Windows.
- Nothing else. The extension reads ZIP files itself (plain Lua), so no `unzip` or `tar` is needed.
## How YTS-Subs works here

The extension looks for the movie by title on yts-subs.com, picks the one whose title is the same (or the first), lists the subtitles in your languages, and downloads the ZIP from the site's own host. It checks the address before it runs `curl`. It does not use any hidden or private interface: it reads the same public pages as a browser.

## Add a source

1. Write a search function that returns results with `provider`, `lang`, `release`, `downloads` and what the download needs.
2. Write a download function that saves one subtitle file.
3. Register both in `SH.search_all` and `SH.download` in `extensions/vlc/subtitle-hub.lua`.
4. Add a test with a fake `runner`, a real call in `extensions/vlc/live_test.lua`, and a line in `extensions/vlc/health_check.lua`.

Rules: no scraping against a site's terms or `robots.txt`, no tricks around limits or login, no copy of another application's user agent. Check the terms of each service before you add it. The web app cannot call Gestdown or YTS-Subs: the services send no CORS header.
