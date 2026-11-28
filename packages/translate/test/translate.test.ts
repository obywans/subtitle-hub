import { describe, expect, it } from "vitest";
import { parse, serialize } from "@subtitle-hub/core";
import { canTranslate, registryLanguages, mockProvider, myMemoryProvider, rewrap, translateSubtitle } from "../src";

const SRT = "1\n00:00:01,000 --> 00:00:02,000\n<i>Hello</i> there\nfriend\n\n2\n00:00:03,000 --> 00:00:04,000\n...\n\n3\n00:00:05,000 --> 00:00:06,000\n{\\an8}Bye\n";

describe("translateSubtitle", () => {
  it("keeps times, tags and line count; skips cues without letters", async () => {
    const { sub, errors } = await translateSubtitle(parse(SRT), mockProvider(), { from: "en", to: "es" });
    expect(errors).toEqual([]);
    expect(sub.cues.map((c) => [c.start, c.end])).toEqual([[1000, 2000], [3000, 4000], [5000, 6000]]);
    expect(sub.cues[0].text.split("\n")).toHaveLength(2);
    expect(sub.cues[0].text).toContain("<i>");
    expect(sub.cues[1].text).toBe("...");
  });
  it("reports progress by chunk", async () => {
    const seen: number[] = [];
    await translateSubtitle(parse(SRT), mockProvider(), { from: "en", to: "es", chunkSize: 2, onProgress: (d) => seen.push(d) });
    expect(seen).toEqual([2, 3]);
  });
  it("a failed chunk keeps original text and lists errors", async () => {
    const { sub, errors } = await translateSubtitle(parse(SRT), mockProvider((t) => t.includes("Bye")), { from: "en", to: "es", chunkSize: 2 });
    expect(errors.map((e) => e.index)).toEqual([2]);
    expect(sub.cues[2].text).toBe("{\\an8}Bye");
    expect(sub.cues[0].text).toContain("[en>es]");
  });
  it("stops on abort", async () => {
    const c = new AbortController();
    c.abort();
    await expect(translateSubtitle(parse(SRT), mockProvider(), { from: "en", to: "es", signal: c.signal })).rejects.toThrow();
  });
  it("output serializes", async () => {
    const { sub } = await translateSubtitle(parse(SRT), mockProvider(), { from: "en", to: "es" });
    expect(serialize(sub)).toContain("00:00:01,000 --> 00:00:02,000");
  });
});

describe("rewrap", () => {
  it("balances lines", () => {
    expect(rewrap("one two three four", 2)).toBe("one two\nthree four");
    expect(rewrap("one", 2)).toBe("one");
    expect(rewrap("a b c", 1)).toBe("a b c");
  });
});

describe("registry", () => {
  it("finds direct and pivot routes", () => {
    const reg = { enes: {}, esen: {}, enfr: {}, fren: {} } as never;
    expect(canTranslate(reg, "en", "es")).toBe("direct");
    expect(canTranslate(reg, "es", "fr")).toBe("pivot");
    expect(canTranslate(reg, "es", "de")).toBe(false);
    expect(registryLanguages(reg)).toEqual(["en", "es", "fr"]);
  });
});

describe("myMemory", () => {
  it("calls the API and checks the status", async () => {
    const ok = myMemoryProvider({ fetch: (async () => new Response(JSON.stringify({ responseStatus: 200, responseData: { translatedText: "Hola" } }))) as never });
    expect(await ok.translate(["Hello"], "en", "es")).toEqual(["Hola"]);
    const bad = myMemoryProvider({ fetch: (async () => new Response(JSON.stringify({ responseStatus: 429, responseDetails: "QUOTA" }))) as never });
    await expect(bad.translate(["Hello"], "en", "es")).rejects.toThrow("QUOTA");
  });
});
