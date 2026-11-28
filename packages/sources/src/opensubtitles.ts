import type { SearchQuery, SearchResult, SubtitleSource } from "./types";

export interface OpenSubtitlesConfig {
  /** The user's own API key from opensubtitles.com. Never ship a shared key in public code. */
  apiKey: string;
  /** Needed to download. Free accounts have a daily quota set by OpenSubtitles. */
  username?: string;
  password?: string;
  appName?: string;
  fetch?: typeof fetch;
  baseUrl?: string;
}

interface Attr { language: string; release: string; download_count?: number; moviehash_match?: boolean; files: { file_id: number; file_name: string }[] }

/**
 * OpenSubtitles REST API (https://api.opensubtitles.com/api/v1). Bring-your-own-key.
 * Not verified against the live service in this repository: needs a real key to test.
 * Browsers cannot set the User-Agent header. The app name goes in "X-User-Agent" as a best effort.
 */
export function openSubtitles(cfg: OpenSubtitlesConfig): SubtitleSource {
  const f = cfg.fetch ?? globalThis.fetch.bind(globalThis);
  let base = cfg.baseUrl ?? "https://api.opensubtitles.com/api/v1";
  let token: string | undefined;
  const headers = (json = false): Record<string, string> => ({
    "Api-Key": cfg.apiKey,
    Accept: "application/json",
    "X-User-Agent": cfg.appName ?? "SubtitleHub v0.1",
    ...(json ? { "Content-Type": "application/json" } : {}),
    ...(token ? { Authorization: `Bearer ${token}` } : {}),
  });

  async function login() {
    if (token || !cfg.username || !cfg.password) return;
    const r = await f(`${base}/login`, { method: "POST", headers: headers(true), body: JSON.stringify({ username: cfg.username, password: cfg.password }) });
    if (!r.ok) throw new Error(`OpenSubtitles login failed (${r.status})`);
    const j = (await r.json()) as { token: string; base_url?: string };
    token = j.token;
    if (j.base_url) base = `https://${j.base_url}/api/v1`;
  }

  return {
    id: "opensubtitles", name: "OpenSubtitles.com", requiresKey: true,
    async search(q: SearchQuery): Promise<SearchResult[]> {
      if (!cfg.apiKey) throw new Error("An OpenSubtitles API key is required");
      const p = new URLSearchParams();
      // The API wants parameters in lower case and sorted by name.
      if (q.hash) p.set("moviehash", q.hash);
      if (q.query) p.set("query", q.query.toLowerCase());
      if (q.languages.length) p.set("languages", q.languages.join(","));
      if (q.season !== undefined) p.set("season_number", String(q.season));
      if (q.episode !== undefined) p.set("episode_number", String(q.episode));
      if (q.year !== undefined) p.set("year", String(q.year));
      p.sort();
      const r = await f(`${base}/subtitles?${p}`, { headers: headers() });
      if (!r.ok) throw new Error(`OpenSubtitles search failed (${r.status})`);
      const j = (await r.json()) as { data: { id: string; attributes: Attr }[] };
      return j.data.flatMap((d) =>
        d.attributes.files.map((file) => ({
          id: d.id, sourceId: "opensubtitles", language: d.attributes.language, release: d.attributes.release,
          fileName: file.file_name, fileId: file.file_id, downloads: d.attributes.download_count, hashMatch: d.attributes.moviehash_match,
        })),
      ).sort((a, b) => Number(b.hashMatch ?? 0) - Number(a.hashMatch ?? 0) || (b.downloads ?? 0) - (a.downloads ?? 0));
    },
    async download(r) {
      await login();
      const res = await f(`${base}/download`, { method: "POST", headers: headers(true), body: JSON.stringify({ file_id: r.fileId, sub_format: "srt" }) });
      if (!res.ok) throw new Error(res.status === 406 ? "OpenSubtitles download quota reached" : `OpenSubtitles download failed (${res.status})`);
      const j = (await res.json()) as { link: string; file_name?: string };
      const file = await f(j.link);
      if (!file.ok) throw new Error(`Download link failed (${file.status})`);
      return { fileName: j.file_name ?? r.fileName, content: await file.text() };
    },
  };
}
