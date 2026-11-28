import { defineConfig } from "vite";
import { readFileSync } from "node:fs";

const version = JSON.parse(readFileSync(new URL("../../package.json", import.meta.url), "utf8")).version;

// base "./" lets the site work under https://user.github.io/repo/ without a path setting.
export default defineConfig({ base: "./", define: { __APP_VERSION__: JSON.stringify(version) }, build: { target: "es2022", outDir: "dist" } });
