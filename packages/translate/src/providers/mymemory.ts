import type { TranslationProvider } from "../types";

/**
 * MyMemory public API. Third-party service with a daily quota. Text leaves the device.
 * Use only after the user agrees. Limits: see https://mymemory.translated.net/doc/spec.php
 */
export function myMemoryProvider(opts: { email?: string; fetch?: typeof fetch } = {}): TranslationProvider {
  const f = opts.fetch ?? globalThis.fetch.bind(globalThis);
  return {
    id: "mymemory", name: "MyMemory (online, daily quota)", kind: "quota",
    privacy: "Your subtitle text is sent to mymemory.translated.net. Daily quota applies.",
    supports: async () => true,
    async translate(texts, from, to, o) {
      const out: string[] = [];
      for (const t of texts) {
        if (t.length > 480) throw new Error("Text is longer than the 500 byte limit of this service");
        const u = new URL("https://api.mymemory.translated.net/get");
        u.searchParams.set("q", t);
        u.searchParams.set("langpair", `${from}|${to}`);
        if (opts.email) u.searchParams.set("de", opts.email);
        const r = await f(u, { signal: o?.signal });
        if (!r.ok) throw new Error(`MyMemory error ${r.status}`);
        const j = (await r.json()) as { responseStatus: number | string; responseData?: { translatedText: string }; responseDetails?: string };
        if (Number(j.responseStatus) !== 200 || !j.responseData) throw new Error(j.responseDetails || "MyMemory refused the request (quota?)");
        out.push(j.responseData.translatedText);
      }
      return out;
    },
  };
}
