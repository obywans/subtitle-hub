import { History, convert, detectLanguage, guessInfo, folderFor, outputName, parse, serialize, type Format, type Subtitle } from "@subtitle-hub/core";
import { bergamotProvider, chromeProvider, myMemoryProvider, translateSubtitle, type TranslationProvider } from "@subtitle-hub/translate";
import { zipSync, strToU8 } from "fflate";
import { download } from "./dom";
import { notify, state, type Item, type Settings } from "./state";
import { t } from "./i18n";

let nextId = 1;
const providers = new Map<string, TranslationProvider>();

export function getProvider(id: Settings["engine"], s: Settings): TranslationProvider {
  if (id === "mymemory") {
    if (!s.myMemoryOk) throw new Error("MyMemory needs your consent in Settings");
    return myMemoryProvider({ email: s.email || undefined });
  }
  if (!providers.has(id)) {
    providers.set(id, id === "chrome" ? chromeProvider() : bergamotProvider({ moduleUrl: new URL("bergamot/translator.js", document.baseURI).href }));
  }
  return providers.get(id)!;
}

export function detect(sub: Subtitle): string | null {
  return detectLanguage(sub.cues.slice(0, 400).map((c) => c.text).join("\n"))?.lang ?? null;
}

export function addItem(name: string, text: string): Item | null {
  try {
    const sub = parse(text);
    const item: Item = { id: nextId++, name, sub, lang: detect(sub), history: new History(sub), status: "idle", progress: 0 };
    state.items.push(item);
    notify();
    return item;
  } catch {
    return null;
  }
}

export async function addFiles(files: FileList | File[]): Promise<string[]> {
  const bad: string[] = [];
  for (const f of Array.from(files)) {
    const text = await f.text();
    if (!addItem(f.name, text)) bad.push(f.name);
  }
  return bad;
}

export const commit = (item: Item, sub: Subtitle) => {
  item.sub = item.history.push(sub);
  item.out = undefined;
  item.status = "idle";
  notify();
};

export interface RunOptions { from: string; to: string; engine: Settings["engine"]; fmt: Format | ""; signal: AbortSignal }

/** Process the items one after the other: translate (optional), then set the output format. */
export async function run(items: Item[], o: RunOptions): Promise<void> {
  items.forEach((i) => { i.status = "queued"; i.progress = 0; i.error = undefined; i.out = undefined; });
  notify();
  for (const item of items) {
    if (o.signal.aborted) { item.status = "idle"; continue; }
    item.status = "working";
    notify();
    try {
      let sub = item.sub;
      let lang = item.lang;
      if (o.to) {
        const from = o.from === "auto" ? item.lang : o.from;
        if (!from) throw new Error(t("errNoLang"));
        if (from === o.to) { item.out = { sub, lang }; }
        else {
          const provider = getProvider(o.engine, state.settings);
          if (!(await provider.supports(from, o.to))) throw new Error(t("errNoModel"));
          const res = await translateSubtitle(sub, provider, { from, to: o.to, signal: o.signal, onProgress: (d, n) => { item.progress = d / n; notify(); } });
          sub = res.sub;
          lang = o.to;
          if (res.errors.length) item.error = t("partialErrors") + " (" + res.errors.length + "): " + res.errors[0].message;
        }
      }
      item.out = { sub: o.fmt && o.fmt !== sub.format ? convert(sub, o.fmt) : sub, lang };
      item.status = "done";
      item.progress = 1;
    } catch (e) {
      item.status = o.signal.aborted ? "idle" : "error";
      item.error = e instanceof Error ? e.message : String(e);
    }
    notify();
  }
}

/** The result of an item: the processed version, or the original. */
export function resultOf(item: Item): { sub: Subtitle; lang: string | null } {
  return item.out ?? { sub: item.sub, lang: item.lang };
}

export function outName(item: Item): string {
  const r = resultOf(item);
  const ext = r.sub.format;
  return item.out && item.out.lang && item.out.lang !== item.lang ? outputName(item.name, item.out.lang, ext) : item.name.replace(/\.[A-Za-z0-9]{2,4}$/, "") + "." + ext;
}

export const outText = (item: Item) => serialize(resultOf(item).sub);

export function downloadItem(item: Item) {
  download(outName(item), outText(item));
}

export function downloadZip(items: Item[], organize: boolean) {
  const files: Record<string, Uint8Array> = {};
  for (const item of items) {
    const base = outName(item);
    const dir = organize ? folderFor(guessInfo(item.name)) + "/" : "";
    let path = dir + base;
    for (let n = 2; files[path]; n++) path = dir + base.replace(/(\.[^.]+)$/, ` (${n})$1`);
    files[path] = strToU8(outText(item));
  }
  const zip = zipSync(files);
  download("subtitles.zip", zip as unknown as BlobPart, "application/zip");
}
