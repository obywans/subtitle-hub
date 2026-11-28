/** "local" runs on the user's device. "browser" uses the browser's own engine. "quota" sends text to a third party. */
export type ProviderKind = "local" | "browser" | "quota";

export interface TranslateOptions {
  signal?: AbortSignal;
}

export interface TranslationProvider {
  id: string;
  name: string;
  kind: ProviderKind;
  /** One sentence for the user: where the text goes. */
  privacy: string;
  /** True when the engine reads HTML-like tags (<i>, <b>, <u>) and keeps them. */
  html?: boolean;
  /** True when the engine can translate this pair. May start a check or download. */
  supports(from: string, to: string): Promise<boolean>;
  /** Translate plain text strings. The result has the same length and order. */
  translate(texts: string[], from: string, to: string, opts?: TranslateOptions): Promise<string[]>;
  dispose?(): void;
}
