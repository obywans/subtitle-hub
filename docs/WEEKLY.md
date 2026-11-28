# Weekly routine

Last sweep: **2026-11-28** (version 0.5.1). Pending: subs4free.info, subs4series.com, english-subtitles.org, justsubtitles.com, subtitrari-noi.ro, thesubtitledb.org, opensubs.app, subdl.net, tvsubs.net, moviesubtitles.org, subtitles.gr (answer, `robots.txt` allows, not analyzed). Retry later: podnapisi.net.

Every week:

1. **Look for new free sources.** Search for sites and APIs that give subtitles without sign-up. Test each with real requests. Read its terms. Write the result in [SOURCES.md](SOURCES.md), also when we do not add it.
2. **Add the ones that work.** Register them in `SH.search_all` and `SH.download`. Add a test with a fake runner and a real call in `extensions/vlc/live_test.lua`.
3. **Release a new version.** Raise the version in `package.json` and in `extensions/vlc/subtitle-hub.lua`. Write `CHANGELOG.md`. Tag `vX.Y.Z`. Push.
4. **Check that it works.** Run `npm test`, `npm run test:lua` and `lua extensions/vlc/live_test.lua`. Open the extension in VLC and run one search and one download.
5. **Look for bugs in the new and the old versions, and fix them.** Read the open issues. The automatic check (below) opens an issue when a source stops working.
6. **Update the date above.**

## Automatic check

`.github/workflows/weekly-check.yml` runs every Monday. It sends one search to each source (no download, so no quota is used). If one fails, it opens an issue.

Run it by hand: `lua extensions/vlc/health_check.lua`.

## Rules

- No sign-up needed for the default use. Personal accounts and keys are optional.
- No ads. No tracking.
- We do not seek credit. Every source keeps its own name and credit.
- No scraping against a site's terms. No tricks around limits or login.
