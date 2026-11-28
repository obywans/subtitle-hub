# Translation

## Engines

| Engine | Where it runs | Languages | Cost | Status |
|---|---|---|---|---|
| Bergamot | Your browser (WebAssembly, CPU) | bg cs de en es et fr it pt ru uk. Other pairs through English. | 0 | Tested in Brave: English to Spanish, SRT and ASS. |
| Chrome Translator API | Your browser (Chrome) | Set by Chrome | 0 | Written to the public spec. Not tested. |
| MyMemory | Third-party server | Many | Daily quota | Mocked test only. Opt-in. |

Not built: OPUS-MT through Transformers.js (Apache-2.0 models, WebGPU or WASM) and NLLB-200 (CC-BY-NC-4.0, non-commercial). The provider interface is ready for them.

## Engines in the page (names)

| In the page | What it is |
|---|---|
| SubtitleHub translator — on your device, free, no limit | Bergamot. Nothing is sent anywhere. 11 languages (no Romanian). |
| Google Chrome translator — built into the browser, free | The Translator API of Chrome. A Google model that runs on your device. Many languages, Romanian included. Only in browsers that have it. |
| MyMemory — online, daily limit | Online service. Your text is sent to it. Off until you agree in Settings. |

The language to translate to has no default: you must choose it. "Only convert the format" converts without translating.

## Why not Google Translate

Google has no free official service for programs. Its official API (Cloud Translation) needs a paid billing account after a small free amount. The free address that the Google Translate web page uses is not a public service: its terms forbid automatic use, it limits and blocks requests, and it can stop at any time. We do not use it, because this project does not go around terms or limits. The Google Chrome translator above is the legal way to use a Google model for free.

## Limits

- First use downloads a model. Size: about 17 MB per direction in the Bergamot registry.
- Each model works in one direction. A pair without English uses two models.
- Chinese is not in the registry. Use the Chrome engine or MyMemory.
- Quality is lower than large online models. Short cues lose context. Check the result.
- Inner ASS tags (for example `{\i1}word{\i0}`) can be lost in translation. Tags at the start and end of a cue are kept.
- The model storage must stay reachable and allow cross-origin reads. If it moves, change `DEFAULT_REGISTRY_URL` in `packages/translate/src/providers/registry.ts`.

## Why not Mozilla's models

Mozilla publishes more language pairs in Firefox Remote Settings. The file CDN answers browser requests with HTTP 406, so a web page cannot download them. A self-hosted mirror would work. The files are large (about 30 MB per direction), so GitHub Pages (1 GB site limit) is not a good place.
