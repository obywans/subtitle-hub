import { FORMATS, outputName, pickSubtitleName, serialize, type Format } from "@subtitle-hub/core";
import { h, ok, toast } from "../dom";
import { t } from "../i18n";
import { addFiles, downloadItem, downloadZip, outName, resultOf, run } from "../pipeline";
import { ensureDir, parseVlc, saveNextToVideo } from "./sources";
import { notify, state } from "../state";
import { kvSet } from "../store";
import { langsFor, langName } from "../langs";

let abort: AbortController | null = null;
let organize = false;
let from = "auto";
let vlcApplied = false;

type Vlc = NonNullable<ReturnType<typeof parseVlc>>;

/** Read the subtitle that sits next to the video from the folder the user allowed. No Explorer, no file picker. */
async function findNextToVideo(vlc: Vlc, target: string, onFiles: (f: File[]) => Promise<void>, pickInput: () => void) {
  try {
    const dir = await ensureDir(); // first: the browser needs the click
    if (dir === undefined) return;
    if (!dir) { pickInput(); return; } // browser without folder access
    const handles = new Map<string, { getFile(): Promise<File> }>();
    for await (const [name, hd] of dir.entries()) if (hd.kind === "file") handles.set(name, hd);
    const chosen = pickSubtitleName([...handles.keys()], vlc.name, target, vlc.sub);
    if (!chosen) { toast(t("vlcNotFound"), "error"); pickInput(); return; }
    await onFiles([await handles.get(chosen)!.getFile()]);
  } catch (e) {
    if (!(e instanceof DOMException && e.name === "AbortError")) toast(e instanceof Error ? e.message : String(e), "error");
  }
}

/** The steps for a user who comes from the VLC extension. They sit at the bottom of the page. */
function vlcSection(vlc: Vlc, target: () => string, needTarget: () => boolean, onFiles: (f: File[]) => Promise<void>, pickInput: () => void): HTMLElement {
  const done = state.items.filter((i) => i.status === "done" && i.out);
  const busy = state.items.some((i) => i.status === "working" || i.status === "queued");
  const find = h("button", { class: "btn primary", disabled: busy, onclick: () => { if (!needTarget()) return; void findNextToVideo(vlc, target(), onFiles, pickInput); } }, t("vlcFind"));
  const save = h("button", { class: "btn primary", disabled: !done.length || busy, onclick: async () => {
    try {
      const dir = await ensureDir(); // first: the browser needs the click
      if (dir === undefined) return;
      for (const it of done) {
        const name = outputName(vlc.name, it.out?.lang ?? target(), "srt");
        const saved = await saveNextToVideo(dir, name, serialize(resultOf(it).sub, "srt"));
        if (saved) ok(`${t("saved")}: ${name}`); else toast(name);
      }
    } catch (e) {
      if (!(e instanceof DOMException && e.name === "AbortError")) toast(e instanceof Error ? e.message : String(e), "error");
    }
  } }, t("saveNextToVideo"));
  return h("div", { class: "card" },
    h("h2", {}, `${t("vlcTitle")}: ${vlc.name}`),
    h("ol", { class: "steps" }, h("li", {}, t("vlcStep1")), h("li", {}, t("vlcStep2")), h("li", {}, t("vlcStep3"))),
    h("div", { class: "toolbar" }, find, save, h("button", { class: "btn ghost", onclick: () => { state.tab = "sources"; notify(); } }, t("vlcFindOnline"))));
}

export function filesView(): HTMLElement {
  const s = state.settings;
  const vlc = parseVlc();
  const chromeHere = "Translator" in globalThis;
  // The language that VLC sends (set in the extension window) wins once per visit. If the SubtitleHub engine
  // does not have it, the Chrome translator is used when the browser has it. Otherwise the user must choose.
  if (vlc && vlc.to && !vlcApplied) {
    vlcApplied = true;
    if (langsFor(s.engine).includes(vlc.to)) s.lastTo = vlc.to;
    else if (chromeHere && langsFor("chrome").includes(vlc.to)) { s.engine = "chrome"; s.lastTo = vlc.to; }
    else { s.lastTo = ""; setTimeout(() => toast(t("engineNoLang"), "error"), 300); }
    void kvSet("settings", s);
  }
  const langs = langsFor(s.engine);
  // A language that this engine does not have is dropped. Nothing is chosen for the user.
  if (s.lastTo && !langs.includes(s.lastTo)) s.lastTo = "";

  const input = h("input", { type: "file", multiple: true, accept: ".srt,.vtt,.ass,.ssa,.sub,.sbv,.txt", class: "sr-only", id: "file-input",
    onchange: async () => { await handle(input.files!); input.value = ""; } });
  const drop = h("label", { class: "drop", for: "file-input", tabindex: "0",
    ondragover: (e: DragEvent) => { e.preventDefault(); drop.classList.add("over"); },
    ondragleave: () => drop.classList.remove("over"),
    ondrop: async (e: DragEvent) => { e.preventDefault(); drop.classList.remove("over"); if (e.dataTransfer?.files) await handle(e.dataTransfer.files); },
    onkeydown: (e: KeyboardEvent) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); input.click(); } } },
    h("strong", {}, t("dropTitle")), h("span", {}, t("dropHint")), h("span", { class: "btn" }, t("chooseFiles")));

  const sel = (id: string, opts: [string, string][], value: string, onch: (v: string) => void, placeholder?: string) => {
    const el = h("select", { id, onchange: () => onch(el.value) },
      placeholder ? h("option", { value: "", disabled: true, selected: !value }, placeholder) : null,
      ...opts.map(([v, l]) => h("option", { value: v, selected: v === value }, l)));
    return el;
  };
  const label = (id: string, text: string, ctl: HTMLElement) => h("div", { class: "field" }, h("label", { for: id }, text), ctl);

  const fmtSel = sel("fmt", [["", t("sameFormat")], ...FORMATS.map((f) => [f, f.toUpperCase()] as [string, string])], s.lastFormat, (v) => { s.lastFormat = v as Format | ""; void kvSet("settings", s); });
  const fromSel = sel("from", [["auto", t("auto")], ...langs.map((c) => [c, langName(c)] as [string, string])], from, (v) => (from = v));
  const toSel = sel("to", langs.map((c) => [c, langName(c)] as [string, string]), s.lastTo, (v) => { s.lastTo = v; void kvSet("settings", s); notify(); }, t("chooseLang"));
  const engSel = sel("engine", [
    ["bergamot", t("engineBergamot")],
    ["chrome", t("engineChrome") + (chromeHere ? "" : " (" + t("notAvailable") + ")")],
    ["mymemory", t("engineMyMemory")],
  ], s.engine, (v) => { s.engine = v as typeof s.engine; void kvSet("settings", s); notify(); });

  /** The language to translate to is required. Without it nothing starts. */
  const needTarget = () => {
    if (toSel.value) return true;
    toast(t("chooseLangFirst"), "error");
    toSel.focus();
    return false;
  };

  const busy = state.items.some((i) => i.status === "working" || i.status === "queued");
  const go = h("button", { class: "btn primary", disabled: !state.items.length || (!busy && !s.lastTo), title: !s.lastTo ? t("chooseLangFirst") : "", onclick: async () => {
    if (busy && abort) { abort.abort(); return; }
    if (!needTarget()) return;
    abort = new AbortController();
    await run(state.items, { from, to: toSel.value, engine: s.engine, fmt: fmtSel.value as Format | "", signal: abort.signal });
    abort = null;
    notify();
  } }, busy ? t("cancel") : t("run"));
  const conv = h("button", { class: "btn", disabled: !state.items.length || busy, onclick: async () => {
    if (!fmtSel.value) { toast(t("needFormat"), "error"); fmtSel.focus(); return; }
    abort = new AbortController();
    await run(state.items, { from, to: "", engine: s.engine, fmt: fmtSel.value as Format, signal: abort.signal });
    abort = null;
    notify();
  } }, t("convertOnly"));

  const help = s.engine === "bergamot" ? t("engineHelpBergamot") : s.engine === "chrome" ? t("engineHelpChrome") : t("engineHelpMyMemory");
  const note = h("p", { class: "note" }, h("strong", {}, t("privacy") + ": "), help);

  const list = state.items.length
    ? h("ul", { class: "files" }, ...state.items.map((it) => h("li", { class: "file " + it.status },
        h("div", { class: "meta" },
          h("strong", {}, it.name),
          h("span", {}, `${it.sub.format.toUpperCase()} · ${it.sub.cues.length} ${t("cues")} · ${it.lang ? langName(it.lang) : "?"}`),
          it.status !== "idle" ? h("span", { class: "badge " + it.status }, statusText(it.status)) : null,
          it.status === "working" ? h("progress", { max: "1", value: String(it.progress), "aria-label": it.name }) : null,
          it.error ? h("span", { class: "err", role: "alert" }, it.error) : null,
          it.out ? h("span", { class: "out" }, "→ " + outName(it)) : null),
        h("div", { class: "actions" },
          h("button", { class: "btn", onclick: () => { state.selected = it.id; state.tab = "editor"; notify(); } }, t("edit")),
          h("button", { class: "btn", onclick: () => downloadItem(it) }, t("download")),
          h("button", { class: "btn ghost", "aria-label": t("remove") + " " + it.name, onclick: () => { state.items = state.items.filter((x) => x !== it); if (state.selected === it.id) state.selected = null; notify(); } }, "✕")))))
    : h("p", { class: "empty" }, t("noFiles"));

  const zipBtn = h("button", { class: "btn", disabled: !state.items.length, onclick: () => downloadZip(state.items, organize) }, t("downloadZip"));
  const org = h("label", { class: "check" }, h("input", { type: "checkbox", checked: organize, onchange: (e: Event) => (organize = (e.target as HTMLInputElement).checked) }), t("organize"));

  // The main tool first. The VLC steps are the last block of the page.
  return h("section", {}, drop, input,
    h("div", { class: "toolbar" }, label("fmt", t("convertTo"), fmtSel), label("from", t("translateFrom"), fromSel), label("to", t("translateTo"), toSel), label("engine", t("engine"), engSel), go, conv),
    note, list, h("div", { class: "toolbar" }, zipBtn, org),
    vlc ? vlcSection(vlc, () => toSel.value, needTarget, (fs) => handle(fs), () => input.click()) : null);

  async function handle(files: FileList | File[]) {
    const before = state.items.length;
    const bad = await addFiles(files);
    if (bad.length) toast(t("errParse") + " " + bad.join(", "), "error");
    const added = state.items.slice(before);
    // Coming from VLC with a language already chosen: translate at once, as .srt.
    if (vlc && added.length && s.lastTo) {
      abort = new AbortController();
      await run(added, { from: "auto", to: s.lastTo, engine: s.engine, fmt: "srt", signal: abort.signal });
      abort = null;
      notify();
    }
  }
}

const statusText = (s: string) => ({ queued: t("queued"), working: t("working"), done: t("done"), error: t("failed"), idle: "" } as Record<string, string>)[s];
