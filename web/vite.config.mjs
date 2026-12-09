import { defineConfig } from "vite";
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

const repoRoot = resolve(import.meta.dirname, "..");

function devDemoAssetsPlugin() {
  return {
    name: "moon-accdb-demo-assets",
    configureServer(server) {
      server.middlewares.use("/demo/sample_orders.baccdb", (_req, res, next) => {
        const p = resolve(repoRoot, "web/public/sample_orders.baccdb");
        if (!existsSync(p)) return next();
        res.setHeader("Content-Type", "application/zip");
        res.end(readFileSync(p));
      });
      // Serve a local Japanese TrueType font during dev/test if installed on the host,
      // avoiding committing multi-megabyte font binaries to the git repository.
      server.middlewares.use("/demo/fallback-font.ttf", (_req, res) => {
        const candidates = [
          "/usr/share/fonts/opentype/ipafont-gothic/ipagp.ttf",
          "/usr/share/fonts/opentype/ipafont-gothic/ipag.ttf",
          "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ];
        const found = candidates.find((p) => existsSync(p));
        if (!found) {
          res.statusCode = 404;
          res.end("No system fallback font found");
          return;
        }
        res.setHeader("Content-Type", "font/ttf");
        res.end(readFileSync(found));
      });
    },
  };
}

export default defineConfig({
  root: resolve(import.meta.dirname),
  base: "./",
  server: {
    fs: {
      allow: [repoRoot],
    },
  },
  optimizeDeps: {
    exclude: ["@sqlite.org/sqlite-wasm"],
  },
  worker: {
    format: "es",
  },
  build: {
    outDir: resolve(repoRoot, "dist/web"),
    emptyOutDir: true,
    target: "es2022",
  },
  plugins: [devDemoAssetsPlugin()],
});
