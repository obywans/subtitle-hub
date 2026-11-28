import { describe, expect, it } from "vitest";
import { pickSubtitleName, History, convert, detectFormat, detectLanguage, findCues, fixOverlaps, guessInfo, mergeCues, movieHashFromChunks, outputName, parse, protectTags, replaceAll, resync, serialize, shift, splitCue, validate, folderFor } from "../src";

const SRT = `1
00:00:01,000 --> 00:00:03,500
Hello <i>world</i>!

2
00:00:04,000 --> 00:00:06,000
Second line
two lines
`;

const ASS = `[Script Info]
ScriptType: v4.00+

[V4+ Styles]
Format: Name, Fontname, Fontsize
Style: Default,Arial,20

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:01.00,0:00:03.50,Default,,0,0,0,,{\\an8}Hello, {\\i1}world{\\i0}!
Dialogue: 1,0:00:04.00,0:00:06.00,Sign,Bob,5,5,5,,Line\\Ntwo
`;

describe("formats", () => {
  it("detects formats", () => {
    expect(detectFormat(SRT)).toBe("srt");
    expect(detectFormat("WEBVTT\n\n00:01.000 --> 00:02.000\nHi")).toBe("vtt");
    expect(detectFormat(ASS)).toBe("ass");
    expect(detectFormat("{25}{50}Hi")).toBe("sub");
    expect(detectFormat("0:00:01.000,0:00:02.000\nHi\n")).toBe("sbv");
    expect(detectFormat("hello")).toBeNull();
  });

  it("round-trips SRT without change", () => {
    expect(serialize(parse(SRT))).toBe(SRT.replace(/\n$/, "") + "\n");
  });

  it("handles BOM, CRLF and missing blank lines", () => {
    const s = parse("\u{FEFF}1\r\n00:00:01,000 --> 00:00:02,000\r\nA\r\n2\r\n00:00:03,000 --> 00:00:04,000\r\nB\r\n");
    expect(s.cues.map((c) => c.text)).toEqual(["A", "B"]);
  });

  it("converts SRT to VTT and back", () => {
    const vtt = serialize(parse(SRT), "vtt");
    expect(vtt.startsWith("WEBVTT\n\n00:00:01.000 --> 00:00:03.500\nHello <i>world</i>!")).toBe(true);
    expect(serialize(parse(vtt), "srt")).toBe(serialize(parse(SRT), "srt"));
  });

  it("keeps VTT ids and settings", () => {
    const v = "WEBVTT\n\nintro\n00:01.000 --> 00:02.000 align:start\nHi\n";
    const s = parse(v);
    expect(s.cues[0].meta).toEqual({ id: "intro", settings: "align:start" });
    expect(serialize(s)).toContain("intro\n00:00:01.000 --> 00:00:02.000 align:start");
  });

  it("round-trips ASS with styles and tags", () => {
    const s = parse(ASS);
    expect(s.cues[0].text).toBe("{\\an8}Hello, {\\i1}world{\\i0}!");
    expect(s.cues[1].meta?.style).toBe("Sign");
    const out = serialize(s);
    expect(out).toContain("[V4+ Styles]");
    expect(out).toContain("Dialogue: 1,0:00:04.00,0:00:06.00,Sign,Bob,5,5,5,,Line\\Ntwo");
    expect(parse(out).cues).toEqual(s.cues);
  });

  it("converts ASS to SRT: i/b/u kept, other tags dropped", () => {
    const srt = serialize(parse(ASS), "srt");
    expect(srt).toContain("Hello, <i>world</i>!");
    expect(srt).not.toContain("an8");
    expect(srt).toContain("Line\ntwo");
  });

  it("converts SRT to ASS and SSA", () => {
    const ass = serialize(parse(SRT), "ass");
    expect(ass).toContain("Hello {\\i1}world{\\i0}!");
    expect(parse(ass).cues[0].start).toBe(1000);
    const ssa = serialize(parse(SRT), "ssa");
    expect(ssa).toContain("[V4 Styles]");
    expect(ssa).toContain("Dialogue: Marked=0,");
    expect(parse(ssa).format).toBe("ssa");
    expect(parse(ssa).cues[1].end).toBe(6000);
  });

  it("MicroDVD uses fps and | for new lines", () => {
    const s = parse("{1}{1}25\n{25}{50}Hi|there\n{75}{100}{y:i}Slanted\n");
    expect(s.fps).toBe(25);
    expect(s.cues[0]).toMatchObject({ start: 1000, end: 2000, text: "Hi\nthere" });
    expect(s.cues[1].text).toBe("<i>Slanted</i>");
    expect(serialize(s, "sub")).toBe("{1}{1}25\n{25}{50}Hi|there\n{75}{100}{y:i}Slanted\n");
    expect(serialize(parse(SRT), "sub", { fps: 24 })).toContain("{24}{84}Hello world!");
  });

  it("SBV round trip", () => {
    const sbv = "0:00:01.000,0:00:02.500\nHello\n\n0:00:03.000,0:00:04.000\nBye\nnow\n";
    expect(serialize(parse(sbv))).toBe(sbv);
    expect(serialize(parse(sbv), "srt")).toContain("00:00:01,000 --> 00:00:02,500");
  });

  it("convert() returns a parsed subtitle in the target format", () => {
    const c = convert(parse(SRT), "vtt");
    expect(c.format).toBe("vtt");
    expect(c.cues).toHaveLength(2);
  });
});

describe("operations", () => {
  const s = parse(SRT);
  it("shifts all or a range, never below 0", () => {
    expect(shift(s, 500).cues[0].start).toBe(1500);
    expect(shift(s, -5000).cues[0].start).toBe(0);
    const r = shift(s, 1000, { from: 1 });
    expect(r.cues[0].start).toBe(1000);
    expect(r.cues[1].start).toBe(5000);
  });
  it("resyncs with two anchors", () => {
    const r = resync(s, 1000, 2000, 4000, 8000);
    expect(r.cues[0].start).toBe(2000);
    expect(r.cues[1].start).toBe(8000);
  });
  it("finds and replaces (plain and regex)", () => {
    expect(findCues(s, "WORLD")).toEqual([0]);
    expect(findCues(s, "WORLD", { caseSensitive: true })).toEqual([]);
    const r = replaceAll(s, "line", "row");
    expect(r.count).toBe(2);
    expect(r.sub.cues[1].text).toBe("Second row\ntwo rows");
    expect(replaceAll(s, "(\\w+) line", "$1 row", { regex: true }).sub.cues[1].text).toContain("Second row");
    expect(replaceAll(s, "a.b", "x").count).toBe(0);
  });
  it("splits and merges", () => {
    const sp = splitCue(parse("1\n00:00:00,000 --> 00:00:10,000\nAAAA BBBB\n"), 0, 5);
    expect(sp.cues).toHaveLength(2);
    expect(sp.cues[0]).toMatchObject({ text: "AAAA", end: 5556 });
    expect(sp.cues[1]).toMatchObject({ text: "BBBB", start: 5556, end: 10000 });
    const m = mergeCues(sp, 0);
    expect(m.cues).toHaveLength(1);
    expect(m.cues[0]).toMatchObject({ start: 0, end: 10000, text: "AAAA\nBBBB" });
    expect(() => splitCue(sp, 0, 0)).toThrow();
  });
  it("validates", () => {
    const bad = parse("1\n00:00:01,000 --> 00:00:03,000\nA\n\n2\n00:00:02,000 --> 00:00:02,000\n\n\n3\n00:00:01,500 --> 00:00:01,000\n" + "x".repeat(60) + "\n");
    const kinds = validate(bad).map((i) => i.kind);
    expect(kinds).toContain("overlap");
    expect(kinds).toContain("zero-duration");
    expect(kinds).toContain("negative-duration");
    expect(kinds).toContain("long-line");
    expect(kinds).toContain("out-of-order");
    expect(validate(s)).toEqual([]);
    const ov = fixOverlaps(parse("1\n00:00:01,000 --> 00:00:03,000\nA\n\n2\n00:00:02,000 --> 00:00:04,000\nB\n"));
    expect(ov.cues[0].end).toBe(2000);
  });
  it("undo and redo", () => {
    const h = new History(s);
    h.push(shift(s, 1000));
    expect(h.current.cues[0].start).toBe(2000);
    expect(h.undo().cues[0].start).toBe(1000);
    expect(h.canRedo).toBe(true);
    expect(h.redo().cues[0].start).toBe(2000);
    h.undo();
    h.push(shift(s, 5));
    expect(h.canRedo).toBe(false);
  });
});

describe("tags", () => {
  it("cuts edge tags and protects inner tags", () => {
    const p = protectTags("{\\an8}Hello <i>big</i> world");
    expect(p.text).toBe("Hello ⟦0⟧big⟦1⟧ world");
    expect(p.restore("Hola ⟦0⟧gran⟦1⟧ mundo")).toBe("{\\an8}Hola <i>gran</i> mundo");
  });
  it("keeps whole-text style tags without placeholders", () => {
    const p = protectTags("<i>Hello there</i>");
    expect(p.text).toBe("Hello there");
    expect(p.restore("Hola")).toBe("<i>Hola</i>");
  });
  it("html mode keeps <i> in the text but still protects ASS blocks", () => {
    const p = protectTags("{\\an8}<i>Hello</i>, friend {\\b1}now", { html: true });
    expect(p.text).toBe("<i>Hello</i>, friend ⟦0⟧now");
    expect(p.restore("<i>Hola</i>, amigo ⟦0⟧ahora")).toBe("{\\an8}<i>Hola</i>, amigo {\\b1}ahora");
  });
  it("puts back an inner style tag that the engine dropped", () => {
    const p = protectTags("Hi <i>you</i> all");
    expect(p.restore("Hola vosotros")).toBe("<i>Hola vosotros</i>");
  });
});

describe("hash, names, language", () => {
  it("computes the OpenSubtitles hash", () => {
    const a = new Uint8Array(65536).fill(1);
    const b = new Uint8Array(65536).fill(2);
    const expected = (BigInt(131072) + 8192n * 0x0101010101010101n + 8192n * 0x0202020202020202n) & 0xffffffffffffffffn;
    expect(movieHashFromChunks(a, b, 131072)).toBe(expected.toString(16).padStart(16, "0"));
  });
  it("matches the Lua extension on the same bytes", () => {
    const N = 200000;
    const b = new Uint8Array(N).map((_, i) => (i * 7 + 3) % 256);
    expect(movieHashFromChunks(b.subarray(0, 65536), b.subarray(N - 65536), N)).toBe("60a0df1f5fa2cd40");
  });
  it("guesses names", () => {
    expect(guessInfo("The.Show.S02E05.1080p.mkv")).toMatchObject({ title: "The Show", season: 2, episode: 5 });
    expect(guessInfo("Some_Movie_(2019)_BluRay.mp4")).toMatchObject({ title: "Some Movie", year: 2019 });
    expect(guessInfo("Series 3x07.avi")).toMatchObject({ season: 3, episode: 7 });
    expect(outputName("Movie.2020.mkv", "es", "srt")).toBe("Movie.2020.es.srt");
    expect(outputName("Movie.2020.en.srt", "es", "vtt")).toBe("Movie.2020.es.vtt");
    expect(folderFor({ title: "The Show", season: 2, episode: 5 })).toBe("The Show/Season 02");
    expect(folderFor({ title: "Movie", year: 2020 })).toBe("Movie (2020)");
  });
  it("picks the subtitle next to the video", () => {
    const names = ["Movie.mkv", "Movie.en.srt", "Movie.es.srt", "Movie.fr.srt", "Other.en.srt", "notes.txt"];
    expect(pickSubtitleName(names, "Movie.mkv", "es")).toBe("Movie.en.srt");
    expect(pickSubtitleName(names, "Movie.mkv", "es", "Movie.fr.srt")).toBe("Movie.fr.srt");
    expect(pickSubtitleName(["Movie.es.srt"], "Movie.mkv", "es")).toBeNull();
    expect(pickSubtitleName(["Movie.ro.srt", "Movie.de.srt"], "Movie.mkv", "es")).toBe("Movie.ro.srt");
    expect(pickSubtitleName(["Movie.mkv"], "Movie.mkv", "es")).toBeNull();
    expect(pickSubtitleName(["Movie 2.en.srt"], "Movie.mkv", "")).toBeNull(); // another movie
    expect(pickSubtitleName(["Movie.en.SRT"], "Movie.mkv", "es")).toBe("Movie.en.SRT");
  });
  it("detects language", () => {
    expect(detectLanguage("I think that you are not going to have this with them and all")?.lang).toBe("en");
    expect(detectLanguage("No sé lo que pasa pero esto no está bien para todos los que son")?.lang).toBe("es");
    expect(detectLanguage("Je ne sais pas ce que vous faites dans cette maison avec nous")?.lang).toBe("fr");
    expect(detectLanguage("Привет, как у тебя дела сегодня вечером")?.lang).toBe("ru");
    expect(detectLanguage("ok")).toBeNull();
  });
});
