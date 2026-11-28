# Architecture

## Parts

```
packages/core        Subtitle engine. No dependencies. Runs in browser and Node.
packages/translate   Engine interface + Bergamot, Chrome, MyMemory providers.
packages/sources     Source interface + OpenSubtitles (your own key).
apps/web             Web app (Vite, plain TypeScript, no framework).
extensions/vlc       VLC 3 extension (one Lua file) + tests.
docs                 Documents.
.github/workflows    CI, site deploy, release.
```

## Data model

A subtitle is a list of cues. A cue has `start`, `end` (milliseconds), `text` and optional `meta`.
Text keeps simple tags as HTML (`<i>`, `<b>`, `<u>`). ASS override blocks stay in the text as they are.
`meta` keeps format data for a round trip: ASS style, layer and margins, VTT id and settings, SRT coordinates.
The ASS header (styles) is kept in `header`.

## Conversion rules

- ASS or SSA to another format: `{\i1}`, `{\b1}`, `{\u1}` become `<i>`, `<b>`, `<u>`. Other override tags are dropped.
- Another format to ASS: the tags go the other way. A default style is added.
- ASS to SSA or the reverse: the default header of the target is used. Your custom styles are lost.
- MicroDVD uses frames. The frame rate is read from the first line `{1}{1}fps`. Default 25.
- VTT to SRT: ids and settings are dropped.

## Providers

`TranslationProvider` has `supports(from, to)` and `translate(texts, from, to)`. `kind` is `local`, `browser` or `quota`. The app shows the kind. To add an engine, implement the interface and add a test with a mocked fetch.

`translateSubtitle` cuts leading and trailing tags, protects inner tags with placeholders, translates in chunks of 40 cues, and puts the text back in the same number of lines. A failed chunk keeps its original text and is reported.

## Decisions

1. **No backend.** GitHub Pages serves static files only. Everything runs in the browser.
2. **Own parsers.** The formats are small. Fewer dependencies. Full control of round trips.
3. **Bergamot copied as static files.** The bundler breaks its worker. `apps/web/scripts/copy-worker.mjs` copies the files to `public/bergamot` before dev and build.
4. **Model source.** Mozilla's model CDN answers browsers with HTTP 406 (tested 2026-11-28). The Bergamot project storage works and allows cross-origin reads.
5. **VLC hand-off through the browser.** VLC 3 Lua cannot send an HTTPS POST with headers through `vlc.stream` (GET only). The extension opens the web app instead. See [vlc.md](vlc.md).
6. **Own API key.** A public repository cannot hold a secret. Each user sets their own OpenSubtitles key. It is stored in IndexedDB on the device.
