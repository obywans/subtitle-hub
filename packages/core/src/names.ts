export interface MediaInfo { title: string; year?: number; season?: number; episode?: number }

/** Guess title, year, season and episode from a file name. */
export function guessInfo(filename: string): MediaInfo {
  const base = filename.replace(/^.*[\\/]/, "").replace(/\.[A-Za-z0-9]{2,4}$/, "");
  const clean = base.replace(/[._]+/g, " ");
  const se = /\bS(\d{1,2})\s?E(\d{1,3})\b/i.exec(clean) ?? /\b(\d{1,2})x(\d{2,3})\b/i.exec(clean);
  const long = /\bSeason\s*(\d{1,2}).*?\bEpisode\s*(\d{1,3})\b/i.exec(clean);
  const m = se ?? long;
  const year = /\b(19\d{2}|20\d{2})\b/.exec(clean);
  const cut = [m?.index, year?.index].filter((x): x is number => x !== undefined && x > 0);
  const title = (cut.length ? clean.slice(0, Math.min(...cut)) : clean).replace(/[\[(].*$/, "").replace(/\s+-\s*$/, "").trim();
  const info: MediaInfo = { title };
  if (year) info.year = Number(year[1]);
  if (m) { info.season = Number(m[1]); info.episode = Number(m[2]); }
  return info;
}

/** "Movie.2020.mkv" + "es" + "srt" gives "Movie.2020.es.srt". */
export function outputName(filename: string, lang: string, ext: string): string {
  let base = filename.replace(/^.*[\\/]/, "");
  const sub = /\.(srt|vtt|ass|ssa|sub|sbv)$/i.test(base);
  base = base.replace(/\.[A-Za-z0-9]{2,4}$/, "");
  if (sub) base = base.replace(/\.[a-z]{2,3}(-[A-Za-z]{2,4})?$/, ""); // drop an old language tag
  return `${base}.${lang}.${ext}`;
}

/** Folder path for a library layout: "Title (Year)" or "Series/Season 01". */
export function folderFor(info: MediaInfo): string {
  if (info.season !== undefined) return `${info.title}/Season ${String(info.season).padStart(2, "0")}`;
  return info.year ? `${info.title} (${info.year})` : info.title;
}

/**
 * Choose the subtitle file next to a video from a list of file names.
 * Only subtitle files that start with the video name (or equal `hint`). The hint wins, then English,
 * then any other language. A file already in the target language is never chosen. Returns null if none fits.
 */
export function pickSubtitleName(names: string[], videoName: string, target = "", hint = ""): string | null {
  const base = videoName.replace(/\.[A-Za-z0-9]{2,4}$/, "");
  const t = target.toLowerCase();
  let best: string | null = null;
  let bestScore = 0;
  for (const n of names) {
    if (!/\.(srt|vtt|ass|ssa|sub|sbv)$/i.test(n) || !(n === hint || n.startsWith(base + "."))) continue; // "Movie 2.srt" is another movie
    const score = n === hint ? 4 : t && n.toLowerCase().includes("." + t + ".") ? 0 : /\.en\./i.test(n) ? 3 : 2;
    if (score > bestScore) { best = n; bestScore = score; }
  }
  return best;
}
