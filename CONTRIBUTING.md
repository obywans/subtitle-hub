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
