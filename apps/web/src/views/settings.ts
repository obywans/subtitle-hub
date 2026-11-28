import { h, ok } from "../dom";
import { setLang, setSkin, t, type Lang } from "../i18n";
import { notify, state } from "../state";
import { kvSet } from "../store";

export function applyTheme() {
  const th = state.settings.theme;
  if (th === "auto") document.documentElement.removeAttribute("data-theme"); else document.documentElement.setAttribute("data-theme", th);
}

export function settingsView(): HTMLElement {
  const s = state.settings;
  const save = () => { void kvSet("settings", s); };
  const f = (id: string, label: string, ctl: HTMLElement) => h("div", { class: "field col" }, h("label", { for: id }, label), ctl);
  const lang = h("select", { id: "ui", onchange: () => { s.uiLang = lang.value as Lang; setLang(s.uiLang); save(); notify(); } },
    h("option", { value: "en", selected: s.uiLang === "en" }, "English"), h("option", { value: "es", selected: s.uiLang === "es" }, "Español"), h("option", { value: "ro", selected: s.uiLang === "ro" }, "Română"));
  const theme = h("select", { id: "theme", onchange: () => { s.theme = theme.value as typeof s.theme; applyTheme(); save(); } },
    ...(["auto", "light", "dark"] as const).map((v) => h("option", { value: v, selected: s.theme === v }, v === "auto" ? t("themeAuto") : v === "light" ? t("themeLight") : t("themeDark"))));
  const skin = h("select", { id: "skin", onchange: () => { s.skin = skin.value as typeof s.skin; setSkin(s.skin); save(); notify(); } },
    h("option", { value: "obiwan", selected: s.skin === "obiwan" }, t("skinObiWan")), h("option", { value: "starwars", selected: s.skin === "starwars" }, t("skinStarWars")), h("option", { value: "classic", selected: s.skin === "classic" }, t("skinClassic")));
  const mm = h("input", { type: "checkbox", id: "mm", checked: s.myMemoryOk, onchange: () => { s.myMemoryOk = mm.checked; save(); } });
  const email = h("input", { id: "email", type: "email", value: s.email, autocomplete: "off", onchange: () => { s.email = email.value.trim(); save(); } });
  const pref = h("input", { id: "pref", type: "text", value: s.prefLangs, onchange: () => { s.prefLangs = pref.value.replace(/\s/g, ""); save(); ok(t("settingsSaved")); } });
  return h("section", {}, f("ui", t("language"), lang), f("theme", t("theme"), theme), f("skin", t("skinLabel"), skin), f("pref", t("languages"), pref),
    h("div", { class: "field" }, mm, h("label", { for: "mm" }, t("myMemoryOk"))), f("email", t("email"), email));
}
