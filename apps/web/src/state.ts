import type { Format, Subtitle, History } from "@subtitle-hub/core";
import type { Lang } from "./i18n";

export interface Item {
  id: number;
  name: string;
  sub: Subtitle;
  lang: string | null;
  history: History<Subtitle>;
  status: "idle" | "queued" | "working" | "done" | "error";
  progress: number;
  error?: string;
  out?: { sub: Subtitle; lang: string | null };
}

export interface Settings {
  uiLang: Lang;
  theme: "auto" | "light" | "dark";
  engine: "bergamot" | "chrome" | "mymemory";
  myMemoryOk: boolean;
  email: string;
  osKey: string;
  osUser: string;
  osPass: string;
  prefLangs: string;
  lastTo: string;
  lastFormat: Format | "";
}

export const defaultSettings = (uiLang: Lang): Settings => ({
  uiLang, theme: "auto", engine: "bergamot", myMemoryOk: false, email: "", osKey: "", osUser: "", osPass: "", prefLangs: "es,en", lastTo: "", lastFormat: "",
});

export const state = {
  items: [] as Item[],
  selected: null as number | null,
  tab: "files" as "files" | "editor" | "sources" | "settings",
  settings: defaultSettings("en"),
};

const listeners = new Set<() => void>();
export const onChange = (fn: () => void) => listeners.add(fn);
export const notify = () => listeners.forEach((fn) => fn());
