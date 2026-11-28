# Contributing

1. Install Node 22.12 or later and Lua 5.1 (or any Lua for the extension tests).
2. Run `npm install`.
3. Run `npm run dev` to start the web app.
4. Before a pull request, run `npm run typecheck`, `npm test` and `npm run test:lua`.

Rules:

- No paid services. No API keys in the code. No analytics.
- Subtitle text must not leave the device unless the user chooses an online engine.
- New format or engine: add tests first. A format needs a round-trip test. An engine needs a mocked test.
- Do not copy code from other projects without a compatible license. VLSub and VLSub OpenSubtitles.com are GPL-3.0. This project is MPL-2.0. Read them for ideas only.
- Write short sentences in docs. One idea per sentence.

## Where to help

- Look for issues with the label [good first issue](https://github.com/obywans/subtitle-hub/labels/good%20first%20issue) or [help wanted](https://github.com/obywans/subtitle-hub/labels/help%20wanted).
- Tell us about a bug: use the bug report form. Give the version and the steps.
- Propose a free subtitle source: use the source form. Read [docs/SOURCES.md](docs/SOURCES.md) first. A source needs no sign-up and has terms that allow it.
- Test on a system we cannot reach: Windows 11 and Linux with VLC 3 are the open items in [docs/TASKS.md](docs/TASKS.md).
- Ask a question or share an idea in [Discussions](https://github.com/obywans/subtitle-hub/discussions).

Every change bumps the version: `package.json`, `VERSION` in `extensions/vlc/subtitle-hub.lua`, and the CHANGELOG. A maintainer can do this for you.
