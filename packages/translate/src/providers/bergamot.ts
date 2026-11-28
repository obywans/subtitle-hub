import type { TranslationProvider } from "../types";
import { DEFAULT_REGISTRY_URL, canTranslate, type Registry } from "./registry";

const escapeHtml = (s: string) => s.replace(/&/g, "&amp;");
const unescapeHtml = (s: string) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&");

interface BatchTranslator {
  translate(r: { from: string; to: string; text: string; html?: boolean; priority?: number }): Promise<{ target: { text: string } }>;
  delete(): void;
}

/**
 * Bergamot (Firefox Translations engine, WebAssembly). Runs on the user's device.
 * Models (CC BY-SA 4.0, Bergamot project) download once from the project storage. Only model files are downloaded. Subtitles never leave the browser.
 * `moduleUrl` must point to the copied translator.js. The worker sits in ./worker/ next to it (see apps/web/scripts/copy-worker.mjs).
 */
export function bergamotProvider(opts: { moduleUrl: string; registryUrl?: string; onStatus?: (s: string) => void }): TranslationProvider {
  let registry: Promise<Registry> | undefined;
  let engine: Promise<BatchTranslator> | undefined;
  const status = opts.onStatus ?? (() => {});

  const loadRegistry = () =>
    (registry ??= fetch(opts.registryUrl ?? DEFAULT_REGISTRY_URL, { credentials: "omit" }).then((r) => {
      if (!r.ok) throw new Error("Cannot load the model list");
      return r.json() as Promise<Registry>;
    }));

  const getEngine = () =>
    (engine ??= (async () => {
      const reg = await loadRegistry();
      const url = URL.createObjectURL(new Blob([JSON.stringify(reg)], { type: "application/json" }));
      const mod = (await import(/* @vite-ignore */ opts.moduleUrl)) as { BatchTranslator: new (o: Record<string, unknown>) => BatchTranslator };
      return new mod.BatchTranslator({ registryUrl: url, pivotLanguage: "en", downloadTimeout: 0 });
    })());

  return {
    id: "bergamot", html: true, name: "Bergamot (local, offline after first download)", kind: "local",
    privacy: "Translation runs in your browser. Only model files download, once, from the Bergamot project storage.",
    async supports(from, to) { return canTranslate(await loadRegistry(), from, to) !== false; },
    async translate(texts, from, to, o) {
      status("loading");
      const e = await getEngine();
      status("translating");
      const out: string[] = [];
      // One request per text: keeps order and lets the engine batch inside.
      const res = await Promise.all(texts.map((text) => e.translate({ from, to, text: escapeHtml(text), html: true })));
      for (const r of res) out.push(unescapeHtml(r.target.text));
      if (o?.signal?.aborted) throw new DOMException("Aborted", "AbortError");
      return out;
    },
    dispose() { engine?.then((e) => e.delete()); engine = undefined; },
  };
}
