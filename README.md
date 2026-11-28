# Subtitle Hub

Free tools for subtitles. Translate, edit and convert subtitle files in your browser. Your files stay on your device.

Spanish: [README.es.md](README.es.md)

## What it has

- **Web app** (GitHub Pages, no server): drag and drop many files, convert between SRT, VTT, ASS, SSA, SUB (MicroDVD) and SBV, translate whole seasons, download one by one or as ZIP, edit with undo and redo, find and replace, shift and re-sync, split and merge, check overlaps, preview on a local video.
- **Translation on your device:** Bergamot (the engine of Firefox Translations) runs in WebAssembly. No API key. No cost. Only the model files download, once.
- **VLC extension (VLC 3):** works like VLSub. Search by hash or name, download and load subtitles from OpenSubtitles inside VLC. A button opens the web app to translate on your device.
- **Shared engine:** one TypeScript library (`packages/core`) reads and writes all formats.

## Free, and what free means here

| Part | Cost | Note |
|---|---|---|
| Software and hosting | 0 | Open source. GitHub Pages. |
| Local translation (Bergamot) | 0 | 11 languages, other pairs go through English. Quality is lower than large online models. |
| Chrome translator (optional) | 0 | Only in browsers that have the Translator API. |
| MyMemory (optional) | 0 with a daily quota | Online. Your text leaves your device. Off until you agree. |
| OpenSubtitles search | Your own free API key | The service sets quotas and terms. This project cannot promise unlimited downloads. |

## Quick start (development)

```bash
npm install
npm run dev        # web app at http://localhost:5173
npm test           # unit tests
npm run test:lua   # tests of the VLC extension helpers
npm run build      # site in apps/web/dist
```

## Install the VLC extension

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
```

macOS and Linux (Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.sh | sh
```

Then quit VLC and open it again. On macOS: menu VLC, Extensions. On Windows: View, Subtitle Hub. Details: [docs/vlc.md](docs/vlc.md). Web app: https://obywans.github.io/subtitle-hub/

## Publish the site

1. Create a public repository and push this code to `main`.
2. In the repository, open Settings, then Pages, and set Source to GitHub Actions.
3. The workflow `.github/workflows/pages.yml` builds and deploys on every push.
4. Set the same address in the VLC extension (field "Site").

## Documents

- [Architecture](docs/architecture.md)
- [Translation engines and limits](docs/translation.md)
- [VLC extension](docs/vlc.md)
- [Privacy](docs/privacy.md)
- [Tasks and known problems](docs/TASKS.md)
- [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [Notices](NOTICE.md)

## License

MPL-2.0. See [LICENSE](LICENSE). Models downloaded at run time have their own license (see [NOTICE.md](NOTICE.md)).
