// Validate every fixture against its JSON Schema, and prove the schemas can fail:
// a schema that accepts anything would make this check worthless, so each schema is also
// run against a mutated copy that must be rejected.
import Ajv2020 from "ajv/dist/2020.js";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

const root = new URL("..", import.meta.url).pathname;
const ajv = new Ajv2020({ strict: false, allErrors: false });
const load = (p) => JSON.parse(readFileSync(p, "utf8"));
const schemaOf = (name) => {
  const s = load(join(root, "schemas", name));
  return ajv.getSchema(s.$id) ?? ajv.compile(s);
};

const rules = [
  [/manifest\.json$/, "manifest.schema.json"],
  [/\.query\.json$/, "query.schema.json"],
  [/\.report\.json$/, "report.schema.json"],
  [/\.form\.json$/, "form.schema.json"],
  [/audit_report\.json$/, "audit-report.schema.json"],
  [/\.display\.json$/, "display-list.schema.json"],
  [/vba\/ir\.json$/, "vba-ir.schema.json"],
  [/vba\/exports\.json$/, "vba-exports.schema.json"],
  [/db\/schema\.json$/, "schema.schema.json"],
  [/raw_dump\/[^/]+\/schema\.json$/, "raw/raw-schema.schema.json"],
];

const walk = (d) =>
  readdirSync(d).flatMap((n) => {
    const p = join(d, n);
    return statSync(p).isDirectory() ? walk(p) : [p];
  });

let failures = 0;
let checked = 0;
const fail = (m) => { console.error("FAIL", m); failures++; };

for (const file of walk(join(root, "fixtures"))) {
  const rel = relative(root, file);
  if (/\/data\/.*\.jsonl$/.test(rel)) {
    const validate = schemaOf("raw/raw-data-row.schema.json");
    readFileSync(file, "utf8").split("\n").filter(Boolean).forEach((line, i) => {
      checked++;
      if (!validate(JSON.parse(line))) fail(`${rel}:${i + 1} ${ajv.errorsText(validate.errors)}`);
    });
    continue;
  }
  if (!file.endsWith(".json")) continue;
  const rule = rules.find(([re]) => re.test(rel));
  if (!rule) { fail(`${rel}: no schema rule`); continue; }
  const validate = schemaOf(rule[1]);
  const doc = load(file);
  checked++;
  if (!validate(doc)) { fail(`${rel} vs ${rule[1]}: ${ajv.errorsText(validate.errors)}`); continue; }

  // The schema must be able to reject: drop a required key, and break the version.
  const mutants = [];
  const keys = Object.keys(doc).filter((k) => !["extra"].includes(k));
  if (keys.length) { const m = structuredClone(doc); delete m[keys[0]]; mutants.push(["drop " + keys[0], m]); }
  const m2 = structuredClone(doc); m2.__unknown = 1; mutants.push(["unknown top-level key", m2]);
  if ("ir_version" in doc) { const m = structuredClone(doc); m.ir_version = 2; mutants.push(["ir_version 2", m]); }
  for (const [what, m] of mutants) {
    if (validate(m)) fail(`${rel}: schema accepted mutant (${what})`);
  }
}

if (failures) { console.error(`${failures} failure(s)`); process.exit(1); }
console.log(`ok: ${checked} documents validated`);
