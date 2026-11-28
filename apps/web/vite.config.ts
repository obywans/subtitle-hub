import { defineConfig } from "vite";

// base "./" lets the site work under https://user.github.io/repo/ without a path setting.
export default defineConfig({ base: "./", build: { target: "es2022", outDir: "dist" } });
