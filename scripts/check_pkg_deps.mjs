// Enforce the dependency direction of docs/architecture.md: ir/* is the contract and must
// not import anything above it. A violation here would let a runtime detail leak into the
// format that every stage shares.
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative, dirname } from "node:path";

const root = new URL("../src", import.meta.url).pathname;
const walk = (d) => readdirSync(d).flatMap((n) => {
  const p = join(d, n);
  return statSync(p).isDirectory() ? walk(p) : [p];
});

// package -> packages it may import (module-relative, "f4ah6o/accdb/" prefix removed)
const allowed = {
  "ir/common": [],
  "ir/expr": [],
  "ir/schema": ["ir/expr"],
  "ir/query": ["ir/common", "ir/expr", "ir/schema"],
  "ir/report": ["ir/common", "ir/expr"],
  "ir/form": ["ir/common", "ir/expr", "ir/report"],
  "ir/vba": ["ir/common"],
  "ir/audit": ["ir/common"],
  "ir/display": ["ir/common"],
  "ir/protocol": ["ir/common", "ir/display"],
  "baccdb": ["ir/common", "ir/schema", "ir/query", "ir/report", "ir/form", "ir/vba"],
  "datasource": ["ir/common"],
};
const prefix = "f4ah6o/accdb/";
let bad = 0;
const seen = new Set();
for (const f of walk(root).filter((p) => p.endsWith("moon.pkg"))) {
  const pkg = relative(root, dirname(f));
  seen.add(pkg);
  const text = readFileSync(f, "utf8");
  const imports = [...text.matchAll(/"f4ah6o\/accdb\/([^"]+)"/g)].map((m) => m[1]);
  const rule = allowed[pkg];
  for (const i of imports) {
    if (i === pkg) { console.error(`${pkg}: imports itself`); bad++; }
    if (rule && !rule.includes(i)) { console.error(`${pkg}: may not import ${prefix}${i}`); bad++; }
    if (!rule && i.startsWith("cmd")) { console.error(`${pkg}: nothing may import cmd/*`); bad++; }
  }
  if (pkg.startsWith("ir/") && !rule) { console.error(`${pkg}: ir package missing from the allow-list`); bad++; }
}
for (const k of Object.keys(allowed)) if (!seen.has(k)) { console.error(`allow-list names missing package ${k}`); bad++; }
if (bad) process.exit(1);
console.log(`ok: ${seen.size} packages respect the dependency direction`);
