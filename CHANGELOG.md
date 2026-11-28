# Changelog

Versions follow Semantic Versioning. To release: update the version in `package.json`, move the notes below, then push a tag `vX.Y.Z`. The release workflow packs the VLC extension.

## 0.1.0 (unreleased)

- Subtitle engine: read, write and convert SRT, VTT, ASS, SSA, SUB (MicroDVD) and SBV. Validate, shift, re-sync, find and replace, split, merge, undo and redo.
- Web app: drag and drop, batch convert and translate, ZIP download, editor with preview, English and Spanish, light and dark theme.
- Translation: Bergamot (local, WebAssembly). Optional: Chrome built-in translator, MyMemory (online, quota, opt-in).
- Source: OpenSubtitles.com with the user's own API key (not tested against the live service).
- VLC 3 extension: hash, hand-off to the web app, load saved subtitle (not tested inside a real VLC window).
