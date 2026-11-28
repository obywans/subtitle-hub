// Broad list for engines that support many languages (Chrome translator, MyMemory).
const WIDE = "af ar az be bg bn bs ca cs da de el en es et eu fa fi fr gl gu he hi hr hu id is it ja kn ko lt lv ml mr ms mt nb nl nn pl pt ro ru sk sl sq sr sv ta te th tl tr uk ur vi zh".split(" ");
// Bergamot models of the project registry. Other pairs go through English.
export const BERGAMOT_LANGS = "bg cs de en es et fr it pt ru uk".split(" ");

export const langsFor = (engine: string) => (engine === "bergamot" ? BERGAMOT_LANGS : WIDE);

export function langName(code: string, ui = document.documentElement.lang || "en"): string {
  try { return `${new Intl.DisplayNames([ui], { type: "language" }).of(code) ?? code} (${code})`; } catch { return code; }
}
