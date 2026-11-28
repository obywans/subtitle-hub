import type { Cue, Issue, Subtitle } from "./types";

const withCues = (sub: Subtitle, cues: Cue[]): Subtitle => ({ ...sub, cues });

/** Move cues by `ms` (negative = earlier). Optional range limits by cue index. Times never go below 0. */
export function shift(sub: Subtitle, ms: number, range?: { from?: number; to?: number }): Subtitle {
  const from = range?.from ?? 0;
  const to = range?.to ?? sub.cues.length - 1;
  return withCues(sub, sub.cues.map((c, i) => (i >= from && i <= to ? { ...c, start: Math.max(0, c.start + ms), end: Math.max(0, c.end + ms) } : c)));
}

/** Linear re-sync: map time a1 to b1 and a2 to b2 (two anchor points). Fixes speed drift. */
export function resync(sub: Subtitle, a1: number, b1: number, a2: number, b2: number): Subtitle {
  if (a1 === a2) throw new Error("Anchor times must differ");
  const k = (b2 - b1) / (a2 - a1);
  const f = (t: number) => Math.max(0, Math.round(b1 + (t - a1) * k));
  return withCues(sub, sub.cues.map((c) => ({ ...c, start: f(c.start), end: f(c.end) })));
}

export function sortCues(sub: Subtitle): Subtitle {
  return withCues(sub, [...sub.cues].sort((a, b) => a.start - b.start || a.end - b.end));
}

export function setText(sub: Subtitle, index: number, text: string): Subtitle {
  return withCues(sub, sub.cues.map((c, i) => (i === index ? { ...c, text } : c)));
}

export function setTimes(sub: Subtitle, index: number, start: number, end: number): Subtitle {
  return withCues(sub, sub.cues.map((c, i) => (i === index ? { ...c, start, end } : c)));
}

export function removeCue(sub: Subtitle, index: number): Subtitle {
  return withCues(sub, sub.cues.filter((_, i) => i !== index));
}

export function insertCue(sub: Subtitle, index: number, cue: Cue): Subtitle {
  const cues = [...sub.cues];
  cues.splice(index, 0, cue);
  return withCues(sub, cues);
}

export interface FindOptions { regex?: boolean; caseSensitive?: boolean }

function makeRe(find: string, o: FindOptions): RegExp {
  const src = o.regex ? find : find.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(src, o.caseSensitive ? "g" : "gi");
}

/** Indexes of cues that match. */
export function findCues(sub: Subtitle, find: string, o: FindOptions = {}): number[] {
  if (!find) return [];
  const re = makeRe(find, o);
  return sub.cues.flatMap((c, i) => (c.text.match(re) ? [i] : []));
}

/** Replace in all cue texts. Returns the new subtitle and the number of replacements. */
export function replaceAll(sub: Subtitle, find: string, rep: string, o: FindOptions = {}): { sub: Subtitle; count: number } {
  if (!find) return { sub, count: 0 };
  const re = makeRe(find, o);
  let count = 0;
  const cues = sub.cues.map((c) => {
    count += (c.text.match(re) ?? []).length;
    return { ...c, text: o.regex ? c.text.replace(re, rep) : c.text.replace(re, () => rep) };
  });
  return { sub: withCues(sub, cues), count };
}

/** Split one cue in two. `at` is a character index in the text. Time splits in proportion to the text. */
export function splitCue(sub: Subtitle, index: number, at: number): Subtitle {
  const c = sub.cues[index];
  const a = c.text.slice(0, at).trim();
  const b = c.text.slice(at).trim();
  if (!a || !b) throw new Error("Split point must leave text on both sides");
  const mid = Math.round(c.start + ((c.end - c.start) * at) / c.text.length);
  const cues = [...sub.cues];
  cues.splice(index, 1, { ...c, end: mid, text: a }, { ...c, meta: c.meta && { ...c.meta, id: "" }, start: mid, text: b });
  return withCues(sub, cues);
}

/** Merge cue `index` with the next one. */
export function mergeCues(sub: Subtitle, index: number): Subtitle {
  const a = sub.cues[index];
  const b = sub.cues[index + 1];
  if (!b) throw new Error("No next cue to merge");
  const cues = [...sub.cues];
  cues.splice(index, 2, { ...a, end: Math.max(a.end, b.end), text: a.text + "\n" + b.text });
  return withCues(sub, cues);
}

export interface ValidateOptions { maxLineLength?: number; maxCps?: number }

export function validate(sub: Subtitle, o: ValidateOptions = {}): Issue[] {
  const maxLine = o.maxLineLength ?? 42;
  const maxCps = o.maxCps ?? 25;
  const out: Issue[] = [];
  sub.cues.forEach((c, i) => {
    const plain = c.text.replace(/\{[^}]*\}|<[^>]*>/g, "");
    if (!plain.trim()) out.push({ index: i, kind: "empty-text", message: "Empty text" });
    if (c.end < c.start) out.push({ index: i, kind: "negative-duration", message: "End is before start" });
    else if (c.end === c.start) out.push({ index: i, kind: "zero-duration", message: "Duration is zero" });
    if (plain.split("\n").some((l) => l.length > maxLine)) out.push({ index: i, kind: "long-line", message: `A line is longer than ${maxLine} characters` });
    const dur = (c.end - c.start) / 1000;
    if (dur > 0 && plain.replace(/\s/g, "").length / dur > maxCps) out.push({ index: i, kind: "too-fast", message: `More than ${maxCps} characters per second` });
    const prev = sub.cues[i - 1];
    if (prev) {
      if (c.start < prev.start) out.push({ index: i, kind: "out-of-order", message: "Starts before the previous cue" });
      else if (c.start < prev.end) out.push({ index: i, kind: "overlap", message: `Overlaps the previous cue by ${prev.end - c.start} ms` });
    }
  });
  return out;
}

/** Fix overlaps by cutting the end of the earlier cue. Returns the new subtitle. */
export function fixOverlaps(sub: Subtitle): Subtitle {
  const cues = sub.cues.map((c) => ({ ...c }));
  for (let i = 1; i < cues.length; i++) if (cues[i].start >= cues[i - 1].start && cues[i].start < cues[i - 1].end) cues[i - 1].end = cues[i].start;
  return withCues(sub, cues);
}

/** Undo/redo over immutable snapshots. */
export class History<T> {
  private past: T[] = [];
  private future: T[] = [];
  constructor(public current: T, private limit = 200) {}
  push(next: T): T {
    this.past.push(this.current);
    if (this.past.length > this.limit) this.past.shift();
    this.future = [];
    return (this.current = next);
  }
  get canUndo() { return this.past.length > 0; }
  get canRedo() { return this.future.length > 0; }
  undo(): T {
    if (this.past.length) { this.future.push(this.current); this.current = this.past.pop()!; }
    return this.current;
  }
  redo(): T {
    if (this.future.length) { this.past.push(this.current); this.current = this.future.pop()!; }
    return this.current;
  }
}
