import { protectTags, type Subtitle } from "@subtitle-hub/core";
import type { TranslationProvider } from "./types";

export interface TranslateSubtitleOptions {
  from: string;
  to: string;
  /** Cues per request. Default 40. */
  chunkSize?: number;
  signal?: AbortSignal;
  /** Called after each chunk with done/total cues. */
  onProgress?: (done: number, total: number) => void;
}

export interface TranslateResult {
  sub: Subtitle;
  /** Cues that failed. They keep the original text. */
  errors: { index: number; message: string }[];
}

/** Put a one-line text back into `lines` balanced lines. */
export function rewrap(text: string, lines: number): string {
  const words = text.split(/\s+/).filter(Boolean);
  if (lines <= 1 || words.length < lines) return words.join(" ");
  const total = words.join(" ").length;
  const out: string[] = [];
  let cur = "";
  for (const w of words) {
    const target = (total / lines) * (out.length + 1);
    const next = cur ? cur + " " + w : w;
    const used = out.join(" ").length + (out.length ? 1 : 0) + next.length;
    if (cur && out.length < lines - 1 && used > target + w.length / 2) { out.push(cur); cur = w; } else cur = next;
  }
  out.push(cur);
  return out.join("\n");
}

/**
 * Translate every cue. Times, styles and tags stay. Tags go through placeholders.
 * A failed chunk keeps the original text and is listed in `errors`.
 */
export async function translateSubtitle(sub: Subtitle, provider: TranslationProvider, o: TranslateSubtitleOptions): Promise<TranslateResult> {
  const size = o.chunkSize ?? 40;
  const cues = sub.cues.map((c) => ({ ...c }));
  const errors: TranslateResult["errors"] = [];
  for (let start = 0; start < cues.length; start += size) {
    if (o.signal?.aborted) throw new DOMException("Aborted", "AbortError");
    const idx = cues.slice(start, start + size).map((_, i) => start + i);
    const prot = idx.map((i) => protectTags(cues[i].text.replace(/\s*\n\s*/g, " "), { html: provider.html }));
    // Cues with only tags or no letters need no translation.
    const todo = idx.map((_, k) => k).filter((k) => /\p{L}/u.test(prot[k].text.replace(/⟦\d+⟧/g, "")));
    try {
      const res = todo.length ? await provider.translate(todo.map((k) => prot[k].text), o.from, o.to, { signal: o.signal }) : [];
      if (res.length !== todo.length) throw new Error("The engine returned a different number of results");
      todo.forEach((k, n) => {
        const i = idx[k];
        const lines = cues[i].text.split("\n").length;
        cues[i].text = rewrap(prot[k].restore(res[n]), lines);
      });
    } catch (e) {
      if (o.signal?.aborted) throw e;
      for (const i of idx) errors.push({ index: i, message: e instanceof Error ? e.message : String(e) });
    }
    o.onProgress?.(Math.min(start + size, cues.length), cues.length);
  }
  return { sub: { ...sub, cues }, errors };
}
