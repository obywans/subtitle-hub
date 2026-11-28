# Tasks and known problems

## Not done (decided or pending)

- [ ] Publish the repository and the site (needs the owner's decision and account).
- [ ] Test the VLC extension dialog, `add_subtitle` and `os.execute` in a real VLC 3 window on macOS, Windows and Linux. (Loading on macOS VLC 3.0.24 is checked.)
- [ ] Test "Save next to the video" in a Chromium browser with a real folder. Not tested.
- [x] OpenSubtitles search and download tested with a real key through curl on macOS (2026-11-28).
- [x] macOS test in a real VLC 3.0.24 window: dialog, search by name, download, auto-load (2026-11-28).
- [ ] More sources: analyze the sites marked "not analyzed yet" in docs/SOURCES.md. Check terms first. Retry Podnapisi.
- [ ] Windows 11: confirm that no console window opens for Gestdown, YTS-Subs, GuessIt and the update check, and that OpenSubtitles.com opens one short window per action.
- [ ] Find a way to call OpenSubtitles.com without a program (would remove the last console windows).
- [ ] Verify the Gestdown language names other than English and Spanish.
- [ ] Windows 11 test of the new extension (curl, dialog, list, download).
- [ ] Search by hash inside a real VLC window.
- [ ] Old item, now partly done: Test OpenSubtitles search and download with a real key. A browser request without a valid key gets a readable 403 (CORS works, tested in Brave 2026-11-28, with and without the `X-User-Agent` header). Quota and terms are not checked.
- [ ] Test the Chrome Translator provider in Chrome.
- [ ] EBU STL (binary) read and write.
- [ ] OPUS-MT provider (Transformers.js, WebGPU or WASM) for more language pairs.
- [ ] Better handling of inner ASS tags during translation.
- [ ] Preview of ASS styles (the preview uses WebVTT).
- [ ] Mirror of Mozilla models if more language pairs are wanted.
- [ ] Check the name "SubtitleHub" for trademark conflicts before a public release.
- [ ] VLC 4 support after its Lua extension API is stable.

## Known problems

- The SubtitleHub translator (Bergamot) has no Romanian. For Romanian use the Google Chrome translator (if the browser has it) or MyMemory. Look for another free local engine that has Romanian.

- Bergamot quality: missing inverted question marks and some dropped words in tests ("¿" lost). This comes from the model.
- ASS to SSA conversion replaces custom styles with a default style.
- Large files (thousands of cues): the editor shows 100 cues per page.
- Plain-text OpenSubtitles password in IndexedDB (see privacy.md).
