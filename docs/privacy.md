# Privacy

- The repository contains a public OpenSubtitles API key (anonymous use, shared daily quota).
- No accounts. No database. No analytics. No ads. No cookies from this app.
- Subtitle files and videos stay on your device. The app reads them in the browser.
- Settings (language, theme, API key, folder permission) are stored in IndexedDB in your browser.
- The OpenSubtitles password, if you enter it, is stored in IndexedDB as plain text. Use a browser profile that only you can open.

## When data leaves your device

| Action | What is sent | To whom |
|---|---|---|
| First translation with Bergamot | Nothing from you. The browser requests model files. | bergamot.s3.amazonaws.com |
| Search on OpenSubtitles | Title, season, episode, languages, video hash, your API key | api.opensubtitles.com |
| Download from OpenSubtitles | File id, your login | api.opensubtitles.com |
| MyMemory (if you agree) | The cue text, language pair, optional email | api.mymemory.translated.net |
| Open the site | A normal page request | GitHub Pages |

When the extension opens, it asks api.github.com for the latest release (GitHub sees your IP address, as for any request). You can turn this off in Settings. The VLC extension searches from your computer with `curl`. Gestdown receives the show name, season, episode and language (no key, no login). YTS-Subs receives the movie title you search and the page and file you open (no key, no login). The Subtitle DB receives the title (with season and episode), the languages and the file you download (no key, no login). OpenSubtitles.com receives the video hash, the title text, the language and the project API key. The extension does not upload video or subtitle files. The "Translate in SubtitleHub" button also sends the video file name, the hash and the file size in the address fragment (after `#`). A browser does not send the fragment to a server.
