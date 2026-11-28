// Copy the Bergamot engine files next to the site. The browser loads them as static files,
// so the bundler does not touch the worker and the WebAssembly file.
import { cpSync, mkdirSync, existsSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
const require = createRequire(import.meta.url);
const pkg = dirname(require.resolve("@browsermt/bergamot-translator/package.json"));
const dst = new URL("../public/bergamot", import.meta.url).pathname;
rmSync(dst, { recursive: true, force: true });
mkdirSync(join(dst, "worker"), { recursive: true });
cpSync(join(pkg, "translator.js"), join(dst, "translator.js"));
for (const f of ["translator-worker.js", "bergamot-translator-worker.js", "bergamot-translator-worker.wasm"]) {
  const src = join(pkg, "worker", f);
  if (!existsSync(src)) throw new Error("Missing " + src);
  cpSync(src, join(dst, "worker", f));
}
console.log("Bergamot files copied to", dst);
