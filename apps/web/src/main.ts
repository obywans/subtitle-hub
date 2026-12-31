import "./style.css";
import { h } from "./dom";
import { getSkin, initialLang, setLang, setSkin, t } from "./i18n";
import { defaultSettings, notify, onChange, state } from "./state";
import { kvGet } from "./store";
import { filesView } from "./views/files";
import { editorView } from "./views/editor";
import { initSources, sourcesView } from "./views/sources";
import { applyTheme, settingsView } from "./views/settings";

const app = document.getElementById("app")!;
const TABS = [["files", "tabFiles"], ["editor", "tabEditor"], ["sources", "tabSources"], ["settings", "tabSettings"]] as const;

/** "SubtitleHub" is shown as two words ("Subtitle" "Hub") by the skin; the text stays "SubtitleHub". */
function nameParts(name: string): (HTMLElement | string)[] {
  const p = /^(.*?)(Hub)$/.exec(name);
  return p && p[1] ? [h("span", { class: "w1" }, p[1]), h("span", { class: "w2" }, p[2])] : [name];
}

function render() {
  const active = document.activeElement as HTMLElement | null;
  const keep = active?.id;
  const view = state.tab === "files" ? filesView() : state.tab === "editor" ? editorView() : state.tab === "sources" ? sourcesView() : settingsView();
  app.replaceChildren(
    h("header", {}, getSkin() !== "classic" ? h("p", { class: "intro" }, t("farAway")) : null, h("h1", { "aria-label": t("appName") }, ...nameParts(t("appName"))), h("p", { class: "tagline" }, t("tagline"))),
    h("main", {},
      h("div", { class: "tabs", role: "tablist", "aria-label": t("appName") }, ...TABS.map(([id, key]) =>
      h("button", { role: "tab", id: "tab-" + id, "aria-selected": String(state.tab === id), class: state.tab === id ? "tab on" : "tab", onclick: () => { state.tab = id; notify(); } }, t(key)))),
      h("div", { role: "tabpanel", "aria-labelledby": "tab-" + state.tab }, view)),
    h("footer", {}, t("footer") + " · SubtitleHub V" + __APP_VERSION__, h("br"), t("tribute")));
  if (keep) document.getElementById(keep)?.focus();
}

async function boot() {
  const saved = await kvGet<Partial<ReturnType<typeof defaultSettings>>>("settings");
  state.settings = { ...defaultSettings(initialLang()), ...saved };
  if (!state.settings.osKey) state.settings.osKey = defaultSettings("en").osKey;
  setLang(state.settings.uiLang);
  setSkin(state.settings.skin === "classic" ? "classic" : state.settings.skin === "starwars" ? "starwars" : "obiwan");
  applyTheme();
  initSources();
  onChange(render);
  document.documentElement.classList.add("fresh"); // entrance animations play only at start, not on every redraw
  setTimeout(() => document.documentElement.classList.remove("fresh"), 2600);
  render();
}
void boot();
