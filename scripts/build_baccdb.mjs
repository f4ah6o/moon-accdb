#!/usr/bin/env node
// Build a `.baccdb` ZIP (normalized IR + real binary `db/data.sqlite`) from a `raw_dump/` directory.
// Usage: node scripts/build_baccdb.mjs <raw_dump_dir> <out.baccdb>
import { DatabaseSync } from "node:sqlite";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { tmpdir } from "node:os";
import {
  accdb_pack_baccdb,
  accdb_prepare_bundle,
} from "../_build/js/release/build/js_bridge/js_bridge.js";

function readDirMap(dir, suffix) {
  const out = {};
  if (!existsSync(dir)) return out;
  for (const name of readdirSync(dir).sort()) {
    if (!name.endsWith(suffix)) continue;
    const stem = name.slice(0, -suffix.length);
    out[stem] = readFileSync(join(dir, name), "utf8");
  }
  return out;
}

export function buildBaccdb(rawDir, outPath) {
  const absRaw = resolve(rawDir);
  const appName = basename(absRaw);
  const input = {
    app_name: appName,
    accdb_file: `${appName}.accdb`,
    schema_json: readFileSync(join(absRaw, "schema.json"), "utf8"),
    data_jsonl: readDirMap(join(absRaw, "data"), ".jsonl"),
    queries_sql: readDirMap(join(absRaw, "queries"), ".sql"),
    reports_txt: readDirMap(join(absRaw, "reports"), ".txt"),
  };
  const inputJson = JSON.stringify(input);
  const prepared = JSON.parse(accdb_prepare_bundle(inputJson));
  if (!prepared.ok) {
    throw new Error(`prepare_bundle failed [${prepared.code}]: ${prepared.error}`);
  }

  const tmp = mkdtempSync(join(tmpdir(), "moon-accdb-sqlite-"));
  const dbFile = join(tmp, "data.sqlite");
  let sqliteBytes;
  try {
    const db = new DatabaseSync(dbFile);
    try {
      db.exec("PRAGMA journal_mode = DELETE;");
      db.exec("BEGIN;");
      for (const ddl of prepared.ddl) {
        db.exec(ddl);
      }
      for (const ins of prepared.inserts) {
        const stmt = db.prepare(ins.sql);
        stmt.run(...ins.params);
      }
      db.exec("COMMIT;");
    } finally {
      db.close();
    }
    sqliteBytes = new Uint8Array(readFileSync(dbFile));
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }

  const packed = accdb_pack_baccdb(inputJson, sqliteBytes);
  if (!packed.ok) {
    throw new Error(`pack_baccdb failed: ${packed.error}`);
  }
  mkdirSync(dirname(resolve(outPath)), { recursive: true });
  writeFileSync(outPath, packed.zip);
  return {
    outPath: resolve(outPath),
    zipBytes: packed.zip.length,
    sqliteBytes: sqliteBytes.length,
    tables: prepared.ddl.length,
    rows: prepared.inserts.length,
  };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const [, , rawDir, outPath] = process.argv;
  if (!rawDir || !outPath) {
    console.error("usage: node scripts/build_baccdb.mjs <raw_dump_dir> <out.baccdb>");
    process.exit(2);
  }
  const info = buildBaccdb(rawDir, outPath);
  console.log(
    `built ${info.outPath} (${info.zipBytes} bytes ZIP, ${info.sqliteBytes} bytes SQLite, ${info.tables} DDL, ${info.rows} rows)`,
  );
}
