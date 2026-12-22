# SubtitleHub

> **Free and open. Nobody has to sign up anywhere, and nobody has to pay for a free service. No ads. We do not seek credit or a name: every source keeps its own credit.**

Free tools for subtitles. Translate, edit and convert subtitle files in your browser. Your files stay on your device.

Spanish: [README.es.md](README.es.md)

Current version: 0.13.6 (see the [Changelog](CHANGELOG.md)). Web app: https://obywans.github.io/subtitle-hub/

## In plain words

<p align="center"><img src="docs/img/web-app.png" alt="SubtitleHub web app: add a subtitle file, choose a language, start" width="100%"></p>

**What it does:** Subtitles for films and series. Open the web page, add a subtitle file, then translate it, correct it or change its format. A VLC add-on finds subtitles for the film you watch.

**For whom:** Anyone who watches films or series with subtitles.

**Can I use it?** Yes. Open the web page. You need no account and pay nothing. Your files stay on your device.

New to these words? A short glossary (repository, open source, plugin, Docker and more) is on https://obywans.github.io/

## What it has

- **Web app** (GitHub Pages, no server): drag and drop many files, convert between SRT, VTT, ASS, SSA, SUB (MicroDVD) and SBV, translate whole seasons, download one by one or as ZIP, edit with undo and redo, find and replace, shift and re-sync, split and merge, check overlaps, preview on a local video.
- **Translation on your device:** Bergamot (the engine of Firefox Translations) runs in WebAssembly. No API key. No cost. Only the model files download, once.
- **VLC extension (VLC 3):** works like VLSub OpenSubtitles.com, with several sources in one list (OpenSubtitles.com, Gestdown, YTS-Subs, The Subtitle DB). Search by hash or name, download and load subtitles inside VLC. A button opens the web app to translate on your device. See [docs/SOURCES.md](docs/SOURCES.md).
- **Languages of the interface:** English, Spanish and Romanian (VLC extension and web app).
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

The script closes VLC if it is open, installs, and opens VLC again. On macOS: menu VLC, Extensions. On Windows and Linux: View, SubtitleHub. Details: [docs/vlc.md](docs/vlc.md). Web app: https://obywans.github.io/subtitle-hub/

Updates: the extension checks for a new version each time it opens and offers a one-click update (see [docs/vlc.md](docs/vlc.md)).

## Publish your own copy of the site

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

## Idea

One free place for subtitles, like a torrent of free sources. We look for new free sources, test each with real requests, and add the ones that work. The last source sweep was on 2026-11-28 (0.13.0 added The Subtitle DB). A workflow checks every source each Monday and opens an issue when one stops working; the last two runs passed. Anyone can help. Anyone can use their own account or key for a source. Nobody has to.

Credits: every source keeps its own name and credit (OpenSubtitles.com, Gestdown and Addic7ed, the Bergamot project and Mozilla, and VLSub as the model for the VLC extension). This project does not claim their work.

Routine for a source sweep: [docs/WEEKLY.md](docs/WEEKLY.md).

## Skins

The web app and the VLC extension have a **skin** setting (Settings). Three skins:

- **Obi-Wan Kenobi** (default): the dedication skin, for the master. Web: night on Tatooine (two suns on the horizon, dunes), serif titles in robe colors, a blue saber with a hilt, a dedication line in the header, and a "Light side" theme in Jedi cream and brown. Messages use lines of Obi-Wan Kenobi: "The Force will be with you. Always." (success), "I have a bad feeling about this." (errors), "These aren't the droids you're looking for." (no result), "Hello there!" (update, no files), "Use the Force" (working), "Your eyes can deceive you. Don't trust them." (partial errors).
- **Star Wars**: a space look (stars, a saber line, gold titles) with film lines such as "May the Force be with you." and "A new hope!".
- **Classic**: plain look and plain words.

The three are available in English, Spanish and Romanian. The designs are original: they use no image, logo or font from any film and do not copy the look of other subtitle tools. The film lines are short quotes used as a tribute.

## Dedication

This project is dedicated to the master, **Obi-Wan Kenobi**. The account that publishes it is called `obywans` in his honour. *Hello there!*

SubtitleHub is a fan tribute and has no link with Lucasfilm or Disney. Star Wars and the names of its characters belong to their owners. The project uses no Star Wars image or logo.

## Contact

obywans@gmail.com

## License

MPL-2.0. See [LICENSE](LICENSE). Models downloaded at run time have their own license (see [NOTICE.md](NOTICE.md)).
