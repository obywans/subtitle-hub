export interface RegistryFile { name: string; size: number; expectedSha256Hash: string }
/** Keys are language pairs without a separator ("enes"). */
export type Registry = Record<string, Record<string, RegistryFile>>;

/**
 * Model list of the Bergamot project (browser-readable, CORS open). Models: CC BY-SA 4.0.
 * Mozilla's model CDN answers browsers with HTTP 406, so it cannot be used from a web page.
 */
export const DEFAULT_REGISTRY_URL = "https://bergamot.s3.amazonaws.com/models/index.json";

/** "direct" if a model exists, "pivot" if the route goes through English, else false. */
export function canTranslate(reg: Registry, from: string, to: string): "direct" | "pivot" | false {
  if (reg[from + to]) return "direct";
  if (from !== "en" && to !== "en" && reg[from + "en"] && reg["en" + to]) return "pivot";
  return false;
}

/** Language codes that appear in the registry. */
export function registryLanguages(reg: Registry): string[] {
  return [...new Set(Object.keys(reg).flatMap((k) => [k.slice(0, 2), k.slice(2, 4)]))].sort();
}
