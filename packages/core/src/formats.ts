import type { Cue, Format, Subtitle } from "./types";
import { fmtAss, fmtSbv, fmtSrt, fmtVtt, parseTime } from "./time";
import { assToHtml, htmlToAss } from "./tags";

const norm = (s: string) => (s.charCodeAt(0) === 0xfeff ? s.slice(1) : s).replace(/\r\n?/g, "\n");

export function detectFormat(input: string): Format | null {
  const t = norm(input).trimStart();
  if (t.startsWith("WEBVTT")) return "vtt";
  if (/^\[Script Info\]/im.test(t) || /^\[Events\]/im.test(t)) {
    return /\[V4\+ Styles\]|ScriptType:\s*v4\.00\+/i.test(t) ? "ass" : /\[V4 Styles\]/i.test(t) ? "ssa" : "ass";
  }
  if (/^\{\d+\}\{\d*\}/m.test(t)) return "sub";
  if (/^\d+:\d{2}:\d{2}\.\d{3},\d+:\d{2}:\d{2}\.\d{3}\s*$/m.test(t)) return "sbv";
  if (/\d+:\d{2}:\d{2}[,.]\d{1,3}\s*-->/.test(t)) return "srt";
  return null;
}

export function parse(input: string, format?: Format): Subtitle {
  const f = format ?? detectFormat(input);
  if (!f) throw new Error("Unknown subtitle format");
  const text = norm(input);
  switch (f) {
    case "srt": return parseSrt(text);
    case "vtt": return parseVtt(text);
    case "ass":
    case "ssa": return parseAss(text, f);
    case "sub": return parseSub(text);
    case "sbv": return parseSbv(text);
  }
}

export function serialize(sub: Subtitle, format: Format = sub.format, opts: { fps?: number } = {}): string {
  const cues = prepareCues(sub, format);
  switch (format) {
    case "srt": return writeSrt(cues);
    case "vtt": return writeVtt(cues, sub);
    case "ass":
    case "ssa": return writeAss(cues, sub, format);
    case "sub": return writeSub(cues, opts.fps ?? sub.fps ?? 25);
    case "sbv": return writeSbv(cues);
  }
}

/** Convert to another format. Same as serialize + parse, so the result is always valid. */
export function convert(sub: Subtitle, to: Format, opts: { fps?: number } = {}): Subtitle {
  return parse(serialize(sub, to, opts), to);
}

const isAss = (f: Format) => f === "ass" || f === "ssa";

/** Adapt cue text when the format family changes (ASS tags to HTML-like tags). */
function prepareCues(sub: Subtitle, to: Format): Cue[] {
  if (isAss(sub.format) && !isAss(to)) return sub.cues.map((c) => ({ ...c, text: assToHtml(c.text) }));
  return sub.cues;
}

// ---------- SRT ----------
const SRT_TIME = /(\d+:\d{2}:\d{2}[,.]\d{1,3})\s*-->\s*(\d+:\d{2}:\d{2}[,.]\d{1,3})(.*)/;

function parseSrt(text: string): Subtitle {
  const cues: Cue[] = [];
  const lines = text.split("\n");
  for (let i = 0; i < lines.length; i++) {
    const m = SRT_TIME.exec(lines[i]);
    if (!m) continue;
    const body: string[] = [];
    let j = i + 1;
    while (j < lines.length && lines[j].trim() !== "") {
      // A number followed by a timing line starts the next cue (missing blank line).
      if (/^\d+$/.test(lines[j].trim()) && j + 1 < lines.length && SRT_TIME.test(lines[j + 1])) break;
      body.push(lines[j]);
      j++;
    }
    const cue: Cue = { start: parseTime(m[1]), end: parseTime(m[2]), text: body.join("\n") };
    if (m[3].trim()) cue.meta = { coords: m[3].trim() };
    cues.push(cue);
    i = j - 1;
  }
  return { format: "srt", cues };
}

function writeSrt(cues: Cue[]): string {
  return cues.map((c, i) => `${i + 1}\n${fmtSrt(c.start)} --> ${fmtSrt(c.end)}${c.meta?.coords ? " " + c.meta.coords : ""}\n${c.text}\n`).join("\n");
}

// ---------- VTT ----------
function parseVtt(text: string): Subtitle {
  const blocks = text.replace(/\n+$/, "").split(/\n{2,}/);
  const cues: Cue[] = [];
  const headerParts: string[] = [];
  blocks.forEach((block, bi) => {
    const lines = block.split("\n");
    if (bi === 0) { // "WEBVTT ..." header block
      if (lines.length > 1) headerParts.push(lines.slice(1).join("\n"));
      return;
    }
    if (/^STYLE|^REGION/.test(lines[0])) { headerParts.push(block); return; }
    if (/^NOTE(\s|$)/.test(lines[0])) return;
    const ti = lines.findIndex((l) => l.includes("-->"));
    if (ti < 0 || ti > 1) return;
    const m = /^(\S+)\s*-->\s*(\S+)(.*)$/.exec(lines[ti].trim());
    if (!m) return;
    const cue: Cue = { start: parseTime(m[1]), end: parseTime(m[2]), text: lines.slice(ti + 1).join("\n") };
    const meta: Record<string, string> = {};
    if (ti === 1) meta.id = lines[0];
    if (m[3].trim()) meta.settings = m[3].trim();
    if (Object.keys(meta).length) cue.meta = meta;
    cues.push(cue);
  });
  return { format: "vtt", cues, header: headerParts.join("\n\n") || undefined };
}

function writeVtt(cues: Cue[], sub: Subtitle): string {
  const head = sub.format === "vtt" && sub.header ? "\n" + sub.header : "";
  const body = cues
    .map((c) => `${c.meta?.id ? c.meta.id + "\n" : ""}${fmtVtt(c.start)} --> ${fmtVtt(c.end)}${c.meta?.settings ? " " + c.meta.settings : ""}\n${c.text.replace(/\n{2,}/g, "\n")}\n`)
    .join("\n");
  return `WEBVTT${head}\n\n${body}`;
}

// ---------- SBV ----------
function parseSbv(text: string): Subtitle {
  const cues: Cue[] = [];
  for (const block of text.replace(/\n+$/, "").split(/\n{2,}/)) {
    const lines = block.split("\n");
    const m = /^(\d+:\d{2}:\d{2}\.\d{3}),(\d+:\d{2}:\d{2}\.\d{3})\s*$/.exec(lines[0] ?? "");
    if (m) cues.push({ start: parseTime(m[1]), end: parseTime(m[2]), text: lines.slice(1).join("\n") });
  }
  return { format: "sbv", cues };
}
function writeSbv(cues: Cue[]): string {
  return cues.map((c) => `${fmtSbv(c.start)},${fmtSbv(c.end)}\n${c.text}\n`).join("\n");
}

// ---------- MicroDVD (sub) ----------
function parseSub(text: string): Subtitle {
  const raw: { s: number; e: number; t: string }[] = [];
  for (const line of text.split("\n")) {
    const m = /^\{(\d+)\}\{(\d*)\}(.*)$/.exec(line);
    if (m) raw.push({ s: Number(m[1]), e: m[2] === "" ? Number(m[1]) : Number(m[2]), t: m[3] });
  }
  let fps = 25;
  if (raw.length && raw[0].s <= 1 && raw[0].e <= 1 && /^\d+(\.\d+)?$/.test(raw[0].t.trim())) {
    fps = Number(raw.shift()!.t.trim());
  }
  const cues = raw.map((r) => ({
    start: Math.round((r.s / fps) * 1000),
    end: Math.round((r.e / fps) * 1000),
    text: r.t.split("|").map((l) => (/^\{y:i\}/i.test(l) ? "<i>" + l.replace(/^\{y:i\}/i, "") + "</i>" : l.replace(/\{[^}]*\}/g, ""))).join("\n"),
  }));
  return { format: "sub", cues, fps };
}
function writeSub(cues: Cue[], fps: number): string {
  const fr = (ms: number) => Math.round((ms / 1000) * fps);
  const lines = [`{1}{1}${fps}`];
  for (const c of cues) {
    const t = c.text
      .split("\n")
      .map((l) => (/^<i>.*<\/i>$/i.test(l) ? "{y:i}" + l.slice(3, -4) : l).replace(/<[^>]*>/g, ""))
      .join("|");
    lines.push(`{${fr(c.start)}}{${fr(c.end)}}${t}`);
  }
  return lines.join("\n") + "\n";
}

// ---------- ASS / SSA ----------
const ASS_HEADER = `[Script Info]
ScriptType: v4.00+
PlayResX: 384
PlayResY: 288
WrapStyle: 0

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Default,Arial,20,&H00FFFFFF,&H000000FF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,2,2,2,10,10,10,1
`;
const SSA_HEADER = `[Script Info]
ScriptType: v4.00
PlayResX: 384
PlayResY: 288

[V4 Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, TertiaryColour, BackColour, Bold, Italic, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, AlphaLevel, Encoding
Style: Default,Arial,20,16777215,65535,65535,0,0,0,1,2,2,2,10,10,10,0,1
`;

function parseAss(text: string, f: "ass" | "ssa"): Subtitle {
  const idx = text.search(/^\[Events\]/im);
  const header = idx < 0 ? text : text.slice(0, idx);
  const events = idx < 0 ? [] : text.slice(idx).split("\n").slice(1);
  let fields = ["layer", "start", "end", "style", "name", "marginl", "marginr", "marginv", "effect", "text"];
  const cues: Cue[] = [];
  for (const line of events) {
    const fm = /^Format:\s*(.*)$/i.exec(line);
    if (fm) { fields = fm[1].split(",").map((s) => s.trim().toLowerCase().replace("marked", "layer")); continue; }
    const dm = /^Dialogue:\s?(.*)$/i.exec(line);
    if (!dm) continue;
    const ti = fields.indexOf("text");
    const parts = dm[1].split(",");
    const vals = parts.slice(0, ti);
    const txt = parts.slice(ti).join(",");
    const get = (k: string) => vals[fields.indexOf(k)] ?? "";
    const start = parseAssTime(get("start"));
    const end = parseAssTime(get("end"));
    if (Number.isNaN(start) || Number.isNaN(end)) continue;
    cues.push({
      start, end,
      text: txt.replace(/\\N/g, "\n"),
      meta: { layer: get("layer").replace(/^Marked=/i, ""), style: get("style"), name: get("name"), marginl: get("marginl"), marginr: get("marginr"), marginv: get("marginv"), effect: get("effect") },
    });
  }
  return { format: f, cues, header: header.replace(/\s+$/, "") + "\n" };
}
function parseAssTime(s: string): number {
  const m = /^(\d+):(\d{2}):(\d{2})[.:](\d{1,2})$/.exec(s.trim());
  return m ? ((Number(m[1]) * 60 + Number(m[2])) * 60 + Number(m[3])) * 1000 + Number(m[4].padEnd(2, "0")) * 10 : NaN;
}
function writeAss(cues: Cue[], sub: Subtitle, f: "ass" | "ssa"): string {
  const header = sub.format === f && sub.header ? sub.header : f === "ass" ? ASS_HEADER : SSA_HEADER;
  const first = f === "ass" ? "Layer" : "Marked";
  const out = [header.replace(/\s+$/, ""), "", "[Events]", `Format: ${first}, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text`];
  for (const c of cues) {
    const m = c.meta ?? {};
    const body = htmlToAss(c.text).replace(/\n/g, "\\N");
    const layer = f === "ssa" ? "Marked=0" : m.layer || "0";
    out.push(`Dialogue: ${layer},${fmtAss(c.start)},${fmtAss(c.end)},${m.style || "Default"},${m.name || ""},${m.marginl || "0"},${m.marginr || "0"},${m.marginv || "0"},${m.effect || ""},${body}`);
  }
  return out.join("\n") + "\n";
}
