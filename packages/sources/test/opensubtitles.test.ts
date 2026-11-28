import { describe, expect, it } from "vitest";
import { openSubtitles } from "../src";

describe("openSubtitles (mocked fetch)", () => {
  it("searches with sorted lower-case params and ranks hash matches first", async () => {
    let url = "";
    let hdr: Record<string, string> = {};
    const src = openSubtitles({
      apiKey: "K",
      fetch: (async (u: string, init: RequestInit) => {
        url = String(u); hdr = init.headers as Record<string, string>;
        return new Response(JSON.stringify({ data: [
          { id: "1", attributes: { language: "es", release: "A", download_count: 500, files: [{ file_id: 11, file_name: "a.srt" }] } },
          { id: "2", attributes: { language: "es", release: "B", download_count: 5, moviehash_match: true, files: [{ file_id: 22, file_name: "b.srt" }] } },
        ] }));
      }) as never,
    });
    const r = await src.search({ query: "The Show", hash: "abc", languages: ["es", "en"], season: 1, episode: 2 });
    expect(url).toBe("https://api.opensubtitles.com/api/v1/subtitles?episode_number=2&languages=es%2Cen&moviehash=abc&query=the+show&season_number=1");
    expect(hdr["Api-Key"]).toBe("K");
    expect(r.map((x) => x.fileId)).toEqual([22, 11]);
  });
  it("needs a key", async () => {
    await expect(openSubtitles({ apiKey: "" }).search({ languages: [] })).rejects.toThrow("API key");
  });
  it("logs in, downloads, and explains the quota error", async () => {
    const calls: string[] = [];
    const src = openSubtitles({
      apiKey: "K", username: "u", password: "p",
      fetch: (async (u: string, init?: RequestInit) => {
        calls.push(String(u));
        if (String(u).endsWith("/login")) return new Response(JSON.stringify({ token: "T", base_url: "vip-api.opensubtitles.com" }));
        if (String(u).endsWith("/download")) return new Response(JSON.stringify({ link: "https://dl/x.srt", file_name: "x.srt" }));
        if (String(u) === "https://dl/x.srt") return new Response("1\n00:00:01,000 --> 00:00:02,000\nHi\n");
        return new Response("", { status: 500 });
      }) as never,
    });
    const d = await src.download({ id: "1", sourceId: "opensubtitles", language: "es", release: "", fileName: "a.srt", fileId: 7 });
    expect(d.content).toContain("Hi");
    expect(calls[1]).toBe("https://vip-api.opensubtitles.com/api/v1/download");
    const q = openSubtitles({ apiKey: "K", fetch: (async () => new Response("", { status: 406 })) as never });
    await expect(q.download({ id: "1", sourceId: "o", language: "es", release: "", fileName: "a", fileId: 1 })).rejects.toThrow("quota");
  });
});
