import { findCues, fixOverlaps, fmtSrt, insertCue, mergeCues, parseTime, removeCue, replaceAll, resync, serialize, setText, setTimes, shift, splitCue, validate } from "@subtitle-hub/core";
import { h, ok, toast } from "../dom";
import { t } from "../i18n";
import { commit } from "../pipeline";
import { notify, state, type Item } from "../state";

const PAGE = 100;
let page = 0;
let videoUrl: string | null = null;
let showIssues = false;
let find = "", rep = "", regex = false, matchCase = false;

export function editorView(): HTMLElement {
  const item = state.items.find((i) => i.id === state.selected);
  if (!item) return h("p", { class: "empty" }, t("pickFile"));
  const h_ = item.history;
  const cues = item.sub.cues;
  const pages = Math.max(1, Math.ceil(cues.length / PAGE));
  page = Math.min(page, pages - 1);

  const num = (id: string, value: string, w = "8ch") => h("input", { id, type: "text", value, style: "width:" + w, inputmode: "numeric" });
  const field = (id: string, label: string, ctl: HTMLElement) => h("div", { class: "field" }, h("label", { for: id }, label), ctl);

  const apply = (fn: () => void) => { try { fn(); } catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); } };

  const undoBtn = h("button", { class: "btn", disabled: !h_.canUndo, onclick: () => { item.sub = h_.undo(); item.out = undefined; notify(); } }, t("undo"));
  const redoBtn = h("button", { class: "btn", disabled: !h_.canRedo, onclick: () => { item.sub = h_.redo(); item.out = undefined; notify(); } }, t("redo"));

  const shiftIn = num("shift", "0", "9ch");
  const shiftBox = h("div", { class: "toolbar" }, field("shift", t("shiftAll"), shiftIn),
    h("button", { class: "btn", onclick: () => apply(() => commit(item, shift(item.sub, -Math.abs(Number(shiftIn.value) || 0)))) }, "− " + t("shiftBack")),
    h("button", { class: "btn", onclick: () => apply(() => commit(item, shift(item.sub, Math.abs(Number(shiftIn.value) || 0)))) }, "+ " + t("shiftFwd")));

  const a = num("sa", "1", "5ch"), at = num("sat", cues[0] ? fmtSrt(cues[0].start) : "00:00:00,000", "13ch");
  const b = num("sb", String(cues.length || 1), "5ch"), bt = num("sbt", cues.length ? fmtSrt(cues[cues.length - 1].start) : "00:00:00,000", "13ch");
  const syncBox = h("details", {}, h("summary", {}, t("syncTitle")), h("p", { class: "note" }, t("syncHelp")),
    h("div", { class: "toolbar" }, field("sa", t("cueA"), a), field("sat", t("newTime"), at), field("sb", t("cueB"), b), field("sbt", t("newTime"), bt),
      h("button", { class: "btn", onclick: () => apply(() => {
        const ca = cues[Number(a.value) - 1], cb = cues[Number(b.value) - 1];
        const ta = parseTime(at.value), tb = parseTime(bt.value);
        if (!ca || !cb || Number.isNaN(ta) || Number.isNaN(tb)) throw new Error("Invalid cue number or time (use 00:00:00,000)");
        commit(item, resync(item.sub, ca.start, ta, cb.start, tb));
      }) }, t("apply"))));

  const fIn = h("input", { id: "find", type: "text", value: find, oninput: (e: Event) => (find = (e.target as HTMLInputElement).value) });
  const rIn = h("input", { id: "rep", type: "text", value: rep, oninput: (e: Event) => (rep = (e.target as HTMLInputElement).value) });
  const frBox = h("details", {}, h("summary", {}, t("findReplace")),
    h("div", { class: "toolbar" }, field("find", t("find"), fIn), field("rep", t("replaceWith"), rIn),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: regex, onchange: (e: Event) => (regex = (e.target as HTMLInputElement).checked) }), t("regex")),
      h("label", { class: "check" }, h("input", { type: "checkbox", checked: matchCase, onchange: (e: Event) => (matchCase = (e.target as HTMLInputElement).checked) }), t("matchCase")),
      h("button", { class: "btn", onclick: () => apply(() => {
        const r = replaceAll(item.sub, find, rep, { regex, caseSensitive: matchCase });
        if (r.count) commit(item, r.sub);
        ok(`${r.count} ${t("replaced")}`);
      }) }, t("replaceAll")),
      h("button", { class: "btn", onclick: () => apply(() => {
        const idx = findCues(item.sub, find, { regex, caseSensitive: matchCase });
        if (idx.length) { page = Math.floor(idx[0] / PAGE); notify(); }
      }) }, t("find"))));

  const issues = validate(item.sub);
  const checkBox = h("div", { class: "toolbar" },
    h("button", { class: "btn", onclick: () => { showIssues = !showIssues; notify(); } }, `${t("validate")} (${issues.length})`),
    h("button", { class: "btn", onclick: () => commit(item, fixOverlaps(item.sub)) }, t("fixOverlaps")),
    h("button", { class: "btn", onclick: () => commit(item, insertCue(item.sub, cues.length, { start: (cues.at(-1)?.end ?? 0) + 100, end: (cues.at(-1)?.end ?? 0) + 2100, text: "" })) }, t("add")));
  const issueList = showIssues
    ? issues.length
      ? h("ul", { class: "issues" }, ...issues.slice(0, 200).map((i) => h("li", {}, h("button", { class: "link", onclick: () => { page = Math.floor(i.index / PAGE); notify(); } }, "#" + (i.index + 1)), " " + i.message)))
      : h("p", { class: "ok" }, t("noIssues"))
    : null;

  const bad = new Set(issues.map((i) => i.index));
  const rows = cues.slice(page * PAGE, (page + 1) * PAGE).map((c, k) => {
    const i = page * PAGE + k;
    const st = h("input", { value: fmtSrt(c.start), "aria-label": t("start") + " " + (i + 1), class: "time", onchange: (e: Event) => {
      const v = parseTime((e.target as HTMLInputElement).value); if (!Number.isNaN(v)) commit(item, setTimes(item.sub, i, v, c.end)); else notify(); } });
    const en = h("input", { value: fmtSrt(c.end), "aria-label": t("end") + " " + (i + 1), class: "time", onchange: (e: Event) => {
      const v = parseTime((e.target as HTMLInputElement).value); if (!Number.isNaN(v)) commit(item, setTimes(item.sub, i, c.start, v)); else notify(); } });
    const tx = h("textarea", { rows: Math.max(2, c.text.split("\n").length), "aria-label": t("text") + " " + (i + 1), onchange: (e: Event) => commit(item, setText(item.sub, i, (e.target as HTMLTextAreaElement).value)) });
    tx.value = c.text;
    return h("tr", { class: bad.has(i) ? "bad" : "" }, h("td", {}, String(i + 1)), h("td", {}, st, en), h("td", {}, tx),
      h("td", { class: "row-actions" },
        h("button", { class: "btn small", onclick: () => apply(() => {
          let at = tx.selectionStart;
          if (!at || at >= tx.value.length) { const mid = Math.floor(tx.value.length / 2); const sp = tx.value.indexOf(" ", mid); at = sp > 0 ? sp : mid; }
          commit(item, splitCue(setText(item.sub, i, tx.value), i, at));
        }) }, t("split")),
        h("button", { class: "btn small", disabled: i >= cues.length - 1, onclick: () => apply(() => commit(item, mergeCues(item.sub, i))) }, t("merge")),
        h("button", { class: "btn small ghost", onclick: () => commit(item, removeCue(item.sub, i)) }, t("del"))));
  });

  const pager = () => pages > 1 ? h("div", { class: "toolbar pager" },
    h("button", { class: "btn small", disabled: page === 0, onclick: () => { page--; notify(); } }, "←"),
    h("span", {}, `${t("page")} ${page + 1} / ${pages}`),
    h("button", { class: "btn small", disabled: page >= pages - 1, onclick: () => { page++; notify(); } }, "→")) : null;

  // Preview: a local video and the current subtitle as a WebVTT track.
  const video = h("video", { controls: true, class: "video", preload: "metadata" });
  if (videoUrl) {
    video.src = videoUrl;
    const vtt = URL.createObjectURL(new Blob([serialize(item.sub, "vtt")], { type: "text/vtt" }));
    video.append(h("track", { kind: "subtitles", src: vtt, default: true, label: item.name }));
  }
  const vin = h("input", { type: "file", accept: "video/*", "aria-label": t("loadVideo"), onchange: () => {
    const f = vin.files?.[0]; if (!f) return;
    if (videoUrl) URL.revokeObjectURL(videoUrl);
    videoUrl = URL.createObjectURL(f); notify(); } });

  return h("section", {}, h("h2", {}, item.name),
    h("div", { class: "toolbar" }, undoBtn, redoBtn), shiftBox, syncBox, frBox, checkBox, issueList,
    h("details", {}, h("summary", {}, t("preview")), h("label", { class: "note" }, t("loadVideo")), vin, video),
    pager(), h("div", { class: "table-wrap" }, h("table", { class: "cues" },
      h("thead", {}, h("tr", {}, h("th", {}, "#"), h("th", {}, t("start") + " / " + t("end")), h("th", {}, t("text")), h("th", {}, ""))),
      h("tbody", {}, ...rows))), pager());
}

export type { Item };
