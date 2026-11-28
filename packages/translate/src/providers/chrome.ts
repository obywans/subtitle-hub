import type { TranslationProvider } from "../types";

// Chrome's built-in Translator API (on-device). Not in every browser.
interface ChromeTranslator { translate(t: string): Promise<string>; destroy?(): void }
interface ChromeTranslatorStatic {
  availability(o: { sourceLanguage: string; targetLanguage: string }): Promise<string>;
  create(o: { sourceLanguage: string; targetLanguage: string }): Promise<ChromeTranslator>;
}
const api = () => (globalThis as unknown as { Translator?: ChromeTranslatorStatic }).Translator;

export function chromeProvider(): TranslationProvider {
  const cache = new Map<string, Promise<ChromeTranslator>>();
  return {
    id: "chrome", name: "Chrome built-in translator", kind: "browser",
    privacy: "The browser translates on your device. Chrome may download a language pack once.",
    async supports(from, to) {
      const T = api();
      if (!T) return false;
      const a = await T.availability({ sourceLanguage: from, targetLanguage: to }).catch(() => "unavailable");
      return a !== "unavailable";
    },
    async translate(texts, from, to) {
      const T = api();
      if (!T) throw new Error("The Translator API is not available in this browser");
      const key = from + ">" + to;
      if (!cache.has(key)) cache.set(key, T.create({ sourceLanguage: from, targetLanguage: to }));
      const tr = await cache.get(key)!;
      const out: string[] = [];
      for (const t of texts) out.push(await tr.translate(t));
      return out;
    },
    dispose() { cache.forEach((p) => p.then((t) => t.destroy?.())); cache.clear(); },
  };
}
