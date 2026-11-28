import { outputName, guessInfo, parse, serialize } from "@subtitle-hub/core";
import { openSubtitles, type SearchResult } from "@subtitle-hub/sources";
import { translateSubtitle } from "@subtitle-hub/translate";
import { download, h, ok as okToast, toast } from "../dom";
import { t } from "../i18n";
import { addItem, detect, getProvider } from "../pipeline";
import { notify, state } from "../state";
import { kvGet, kvSet } from "../store";

/** Parameters that the VLC extension puts in the URL fragment: #/vlc?name=...&hash=...&lang=es,en&to=es */
export interface VlcParams { name: string; hash: string; langs: string[]; to: string; dir: string; sub: string }

export function parseVlc(): VlcParams | null {
  const m = /^#\/vlc\?(.*)$/.exec(location.hash);
  if (!m) return null;
  const p = new URLSearchParams(m[1]);
  const name = p.get("name") ?? "";
  if (!name) return null;
  return { name, hash: p.get("hash") ?? "", langs: (p.get("lang") ?? "").split(",").filter(Boolean), to: p.get("to") ?? "", dir: p.get("dir") ?? "", sub: p.get("sub") ?? "" };
}

let results: SearchResult[] = [];
let searching = false;
let q = { query: "", season: "", episode: "", year: "", langs: "", hash: "" };
let vlc: VlcParams | null = null;
let autoDone = false;
let busyId = "";

export function initSources() {
  vlc = parseVlc();
  if (vlc) {
    const info = guessInfo(vlc.name);
    q = { query: info.title, season: info.season?.toString() ?? "", episode: info.episode?.toString() ?? "", year: info.year?.toString() ?? "", langs: vlc.langs.join(",") || state.settings.prefLangs, hash: vlc.hash };
    state.tab = "files"; // the Files tab shows the "From VLC" steps
  }
}

function source() {
  const s = state.settings;
  return openSubtitles({ apiKey: s.osKey, username: s.osUser || undefined, password: s.osPass || undefined });
}

async function search() {
  searching = true; results = []; notify();
  try {
    results = await source().search({
      query: q.query || undefined, hash: q.hash || undefined, languages: q.langs.split(",").map((x) => x.trim()).filter(Boolean),
      season: q.season ? Number(q.season) : undefined, episode: q.episode ? Number(q.episode) : undefined, year: q.year ? Number(q.year) : undefined,
    });
    if (!results.length) toast(t("droids"));
  } catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); }
  searching = false; notify();
}

// eslint-disable-next-line @typescript-eslint/no-explicit-any
type DirHandle = any;

/**
 * Get the video folder. Call it first in a click handler: the browser allows the folder picker
 * and the permission prompt only shortly after a click, not after a long download or translation.
 * Returns null when the browser has no folder access (the file is then downloaded).
 */
export async function ensureDir(): Promise<DirHandle | null> {
  const w = window as never as { showDirectoryPicker?: (o: unknown) => Promise<DirHandle> };
  if (!w.showDirectoryPicker) return null;
  let dir = await kvGet<DirHandle>("dirHandle");
  // One saved folder is not valid for a video in another folder.
  if (dir && vlc?.dir && dir.name !== vlc.dir) dir = undefined;
  if (dir && (await dir.requestPermission?.({ mode: "readwrite" })) !== "granted") dir = undefined;
  if (!dir) {
    toast(t("pickFolder") + (vlc?.dir ? ": " + vlc.dir : ""));
    dir = await w.showDirectoryPicker({ mode: "readwrite" });
    if (vlc?.dir && dir.name !== vlc.dir && !confirm(`${dir.name} ≠ ${vlc.dir}. ${t("folderDiffers")}`)) return undefined;
    await kvSet("dirHandle", dir);
  }
  return dir;
}

export async function saveNextToVideo(dir: DirHandle | null, name: string, text: string): Promise<boolean> {
  if (!dir) { download(name, text); return false; }
  const exists = await dir.getFileHandle(name).then(() => true, () => false);
  if (exists && !confirm(`${name}: ${t("replaceFile")}`)) return false;
  const fh = await dir.getFileHandle(name, { create: true });
  const wr = await fh.createWritable();
  await wr.write(text);
  await wr.close();
  return true;
}

/** Download a result, translate it if needed and save it next to the video. */
async function getForVideo(r: SearchResult) {
  busyId = r.id + ":" + r.fileId; notify();
  try {
    const dir = await ensureDir(); // first: needs the click
    if (dir === undefined) return;
    const d = await source().download(r);
    let sub = parse(d.content);
    const have = r.language.slice(0, 2).toLowerCase();
    const want = (vlc?.to || "").toLowerCase();
    let lang = have;
    if (want && want !== have) {
      const provider = getProvider(state.settings.engine, state.settings);
      if (!(await provider.supports(have, want))) throw new Error(t("errNoModel") + ` (${have} → ${want})`);
      toast(t("working") + "…");
      const res = await translateSubtitle(sub, provider, { from: have, to: want });
      if (res.errors.length === sub.cues.length) throw new Error(res.errors[0].message);
      sub = res.sub; lang = want;
      if (res.errors.length) toast(t("partialErrors"), "error");
    }
    const name = outputName(vlc?.name ?? d.fileName, lang, "srt");
    const ok = await saveNextToVideo(dir, name, serialize(sub, "srt"));
    if (ok) okToast(`${t("saved")}: ${name}`); else toast(name);
  } catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); }
  busyId = ""; notify();
}

const SUB_RE = /\.(srt|vtt|ass|ssa|sub|sbv)$/i;

/** Pick a subtitle file. Starts in the video folder when the browser allows it. */
async function chooseFile(dir: DirHandle | null): Promise<File | null> {
  const w = window as never as { showOpenFilePicker?: (o: unknown) => Promise<DirHandle[]> };
  if (w.showOpenFilePicker) {
    const [fh] = await w.showOpenFilePicker({ startIn: dir ?? "downloads", types: [{ description: "Subtitles", accept: { "text/plain": [".srt", ".vtt", ".ass", ".ssa", ".sub", ".sbv"] } }] });
    return fh.getFile();
  }
  return new Promise((res) => {
    const inp = h("input", { type: "file", accept: ".srt,.vtt,.ass,.ssa,.sub,.sbv", onchange: () => res(inp.files?.[0] ?? null) });
    inp.click();
  });
}

/** Translate a subtitle that already exists: find it next to the video or ask for it. Save the result next to the video. */
async function translateLocal() {
  if (!vlc) return;
  busyId = "local"; notify();
  try {
    const dir = await ensureDir(); // first: needs the click
    if (dir === undefined) return;
    const base = vlc.name.replace(/\.[A-Za-z0-9]{2,4}$/, "");
    const want = (vlc.to || state.settings.lastTo || "").toLowerCase();
    let file: File | null = null;
    if (dir) {
      const found: { name: string; h: DirHandle }[] = [];
      for await (const [name, hd] of dir.entries()) if (hd.kind === "file" && SUB_RE.test(name) && name.startsWith(base)) found.push({ name, h: hd });
      // Not the target language. Prefer English, then the first.
      const src = found.filter((f) => !want || !f.name.toLowerCase().includes("." + want + ".")).sort((a, b) => Number(/\.en\./i.test(b.name)) - Number(/\.en\./i.test(a.name)))[0];
      if (src) file = await src.h.getFile();
    }
    if (!file) file = await chooseFile(dir);
    if (!file) return;
    const sub = parse(await file.text());
    const tag = /\.([a-z]{2})\.[a-z]+$/i.exec(file.name)?.[1]?.toLowerCase();
    const from = tag ?? detect(sub);
    if (!from) throw new Error(t("errNoLang"));
    const to = want || state.settings.prefLangs.split(",").map((x) => x.trim()).find((x) => x && x !== from) || "";
    if (!to) throw new Error(t("noTarget"));
    if (to === from) throw new Error(t("sameLang"));
    const provider = getProvider(state.settings.engine, state.settings);
    if (!(await provider.supports(from, to))) throw new Error(t("errNoModel") + ` (${from} → ${to})`);
    toast(`${t("translating")} ${from} → ${to}…`);
    const res = await translateSubtitle(sub, provider, { from, to });
    if (res.errors.length === sub.cues.length) throw new Error(res.errors[0].message);
    if (res.errors.length) toast(t("partialErrors"), "error");
    const name = outputName(vlc.name, to, "srt");
    const ok = await saveNextToVideo(dir, name, serialize(res.sub, "srt"));
    if (ok) okToast(`${t("saved")}: ${name}`); else toast(name);
  } catch (e) {
    if (!(e instanceof DOMException && e.name === "AbortError")) toast(e instanceof Error ? e.message : String(e), "error");
  }
  busyId = ""; notify();
}

export function sourcesView(): HTMLElement {
  const s = state.settings;
  const save = () => void kvSet("settings", s);
  const inp = (id: string, label: string, value: string, on: (v: string) => void, type = "text", w?: string) =>
    h("div", { class: "field col" }, h("label", { for: id }, label), h("input", { id, type, value, autocomplete: "off", style: w ? "width:" + w : undefined, onchange: (e: Event) => on((e.target as HTMLInputElement).value) }));

  if (vlc && s.osKey && !autoDone && !searching) { autoDone = true; void search(); }

  const card = vlc ? h("div", { class: "card" }, h("strong", {}, t("fromVideo") + ": "), vlc.name, vlc.hash ? h("code", {}, " " + vlc.hash) : null) : null;
  const list = results.length ? h("ul", { class: "files" }, ...results.map((r) => h("li", { class: "file" },
    h("div", { class: "meta" }, h("strong", {}, r.release || r.fileName), h("span", {}, `${r.language} · ${r.downloads ?? 0} ↓`), r.hashMatch ? h("span", { class: "badge done" }, t("hashMatch")) : null),
    h("div", { class: "actions" },
      h("button", { class: "btn", onclick: async () => {
        try { const d = await source().download(r); const it = addItem(d.fileName, d.content); if (it) { state.tab = "files"; notify(); } else toast(t("errParse"), "error"); }
        catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); } } }, t("use")),
      vlc ? h("button", { class: "btn primary", disabled: busyId === r.id + ":" + r.fileId, onclick: () => void getForVideo(r) }, t("saveNextToVideo")) : null)))) : null;

  const needKey = !s.osKey ? h("div", { class: "card", role: "alert" }, h("p", {}, t("osNeedKey")), h("a", { class: "btn primary", href: "https://www.opensubtitles.com/consumers", target: "_blank", rel: "noopener noreferrer" }, t("osLink"))) : null;
  const local = vlc ? h("div", { class: "card" }, h("h2", {}, t("localTitle")), h("p", { class: "note" }, t("localHelp")),
    h("button", { class: "btn primary", disabled: busyId === "local", onclick: () => void translateLocal() }, t("localBtn"))) : null;
  return h("section", {}, card, local, needKey,
    h("p", { class: "note" }, t("osHelp")), h("p", { class: "note" }, h("strong", {}, t("privacy") + ": "), t("osPrivacy")),
    h("div", { class: "toolbar" },
      inp("oskey", t("osKey"), s.osKey, (v) => { s.osKey = v.trim(); save(); }, "password"),
      inp("osuser", t("osUser"), s.osUser, (v) => { s.osUser = v.trim(); save(); }),
      inp("ospass", t("osPass"), s.osPass, (v) => { s.osPass = v; save(); }, "password")),
    h("div", { class: "toolbar" },
      inp("q", t("query"), q.query, (v) => (q.query = v)), inp("qs", t("season"), q.season, (v) => (q.season = v), "text", "6ch"), inp("qe", t("episode"), q.episode, (v) => (q.episode = v), "text", "6ch"),
      inp("ql", t("languages"), q.langs || s.prefLangs, (v) => (q.langs = v), "text", "14ch"),
      h("button", { class: "btn primary", disabled: searching, onclick: () => void search() }, t("search"))),
    h("h2", {}, t("results")), list ?? h("p", { class: "empty" }, "—"));
}
