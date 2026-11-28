import { getSkin, t } from "./i18n";
// Tiny DOM helper. Text is always set with textContent or text nodes, never as HTML.
type Kid = Node | string | null | false | undefined;
// eslint-disable-next-line @typescript-eslint/no-explicit-any
export function h<K extends keyof HTMLElementTagNameMap>(tag: K, props: Record<string, any> = {}, ...kids: Kid[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (v === undefined || v === null || v === false) continue;
    if (k.startsWith("on") && typeof v === "function") el.addEventListener(k.slice(2).toLowerCase(), v);
    else if (k === "class") el.className = v;
    else if (k in el && k !== "list" && k !== "form") (el as never as Record<string, unknown>)[k] = v;
    else el.setAttribute(k, v === true ? "" : String(v));
  }
  for (const kid of kids) if (kid) el.append(kid);
  return el;
}

export function toast(msg: string, kind: "info" | "ok" | "error" = "info") {
  document.getElementById("live")!.textContent = msg;
  // Success and error carry a short line from the films. Plain information does not.
  const quote = getSkin() !== "starwars" ? "" : kind === "ok" ? t("forceWith") : kind === "error" ? t("badFeeling") : "";
  const el = h("div", { class: "toast " + kind, role: kind === "error" ? "alert" : "status" }, quote ? h("strong", {}, quote) : null, quote ? h("br") : null, msg);
  document.body.append(el);
  setTimeout(() => el.remove(), kind === "error" ? 8000 : 3500);
}

/** A success message with the line "May the Force be with you." */
export const ok = (msg: string) => toast(msg, "ok");

export function download(name: string, data: BlobPart, type = "text/plain;charset=utf-8") {
  const url = URL.createObjectURL(new Blob([data], { type }));
  const a = h("a", { href: url, download: name });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10000);
}
