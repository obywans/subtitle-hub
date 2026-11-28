import type { TranslationProvider } from "../types";

/** Test engine. Wraps each text with the language pair. */
export function mockProvider(fail?: (text: string) => boolean): TranslationProvider {
  return {
    id: "mock", name: "Mock", kind: "local", privacy: "Test only.",
    supports: async () => true,
    translate: async (texts, from, to) => texts.map((t) => {
      if (fail?.(t)) throw new Error("mock failure");
      return `[${from}>${to}] ${t}`;
    }),
  };
}
