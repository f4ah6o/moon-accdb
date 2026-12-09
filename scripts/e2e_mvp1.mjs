#!/usr/bin/env node
// MVP 1 end-to-end verification in Node:
//   raw_dump -> .baccdb ZIP (with real SQLite DB) -> unpack -> SQLite query
//   -> MoonBit layout -> SVG (multi-page Japanese) -> bdf.mbt PDF (Japanese font subset)
//   + explicit refusal check for R_受注明細書 (unimplemented VBA UDF `税込`).
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { buildBaccdb } from "./build_baccdb.mjs";
import {
  accdb_open_package,
  accdb_run_report,
} from "../_build/js/release/build/js_bridge/js_bridge.js";
import { exportDiagramToPdf } from "../web/src/pdf_export.mjs";

const tmp = mkdtempSync(join(tmpdir(), "moon-accdb-e2e-"));
try {
  const baccdbPath = join(tmp, "sample_orders.baccdb");
  const buildInfo = buildBaccdb("fixtures/raw_dump/sample_orders", baccdbPath);
  assert.ok(buildInfo.zipBytes > 500, "expected non-empty .baccdb ZIP");
  assert.ok(buildInfo.sqliteBytes >= 4096, "expected real SQLite database bytes");
  assert.ok(buildInfo.rows >= 40, `expected >= 40 inserted rows, got ${buildInfo.rows}`);

  const zipBytes = new Uint8Array(readFileSync(baccdbPath));
  const opened = accdb_open_package(zipBytes);
  assert.equal(opened.ok, true, `open_package failed: ${opened.error}`);
  assert.ok(opened.sqlite_bytes.length >= 4096, "expected sqlite_bytes inside .baccdb");
  const meta = JSON.parse(opened.meta_json);
  assert.equal(meta.manifest.app_name, "sample_orders");

  // Write extracted db/data.sqlite to temp file and query via node:sqlite (synchronous).
  const dbPath = join(tmp, "extracted.sqlite");
  writeFileSync(dbPath, opened.sqlite_bytes);
  const db = new DatabaseSync(dbPath, { readOnly: true });
  const queryCb = (sql, paramsJson) => {
    try {
      const params = JSON.parse(paramsJson);
      const stmt = db.prepare(sql);
      const cols = stmt.columns().map((c) => c.name);
      const rawRows = stmt.all(...params);
      const rows = rawRows.map((r) => cols.map((c) => (r[c] === undefined ? null : r[c])));
      return JSON.stringify({ columns: cols, rows });
    } catch (err) {
      return JSON.stringify({ error: String(err?.message ?? err) });
    }
  };

  try {
    // 1. Run MVP-1 clean report `R_受注一覧` (should paginate onto >= 2 A4 pages).
    const res = JSON.parse(
      accdb_run_report("R_受注一覧", JSON.stringify({ param_0: "2026-11-01" }), queryCb),
    );
    assert.equal(res.ok, true, `R_受注一覧 failed: ${res.error}`);
    assert.ok(res.svgs.length >= 2, `expected >= 2 pages, got ${res.svgs.length}`);
    assert.ok(res.svgs[0].includes("受注明細一覧表"), "page 1 SVG should contain Japanese title");
    assert.ok(res.svgs[0].includes("ボルトM8"), "page 1 SVG should contain Japanese product name");
    assert.ok(res.svgs[0].includes("1,200"), "page 1 SVG should contain exact formatted Currency 1,200");
    assert.ok(
      res.svgs[0].includes(`1/${res.svgs.length}`),
      `page 1 SVG should show 1/${res.svgs.length}`,
    );
    assert.ok(
      res.svgs[res.svgs.length - 1].includes(`${res.svgs.length}/${res.svgs.length}`),
      "last page SVG should show N/N",
    );

    // 2. Export PDF via bdf.mbt with Japanese TrueType font if available on system.
    const fontCandidates = [
      "/usr/share/fonts/opentype/ipafont-gothic/ipagp.ttf",
      "/usr/share/fonts/opentype/ipafont-gothic/ipag.ttf",
      "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
    ];
    const fontPath = fontCandidates.find((p) => existsSync(p));
    assert.ok(fontPath, "expected a system TTF font for PDF verification");
    const fallbackFont = new Uint8Array(readFileSync(fontPath));
    const pdf = await exportDiagramToPdf(res.bdf_diagram, { fallbackFont, compress: true });
    assert.equal(
      new TextDecoder().decode(pdf.bytes.slice(0, 5)),
      "%PDF-",
      "PDF must start with %PDF-",
    );
    assert.equal(pdf.pages, res.svgs.length, "PDF page count must match SVG preview page count");
    assert.ok(pdf.fonts >= 1, "PDF must embed at least 1 font");
    assert.deepEqual(
      pdf.warnings,
      [],
      `PDF export produced unexpected warnings: ${pdf.warnings.join("; ")}`,
    );

    // 3. Run `R_受注明細書` (uses VBA UDF `=税込([金額])`): must explicitly refuse in MVP 1!
    const vbaRes = JSON.parse(
      accdb_run_report("R_受注明細書", JSON.stringify({ param_0: "2026-11-01" }), queryCb),
    );
    assert.equal(vbaRes.ok, false, "R_受注明細書 must refuse unimplemented VBA UDF in MVP 1");
    assert.equal(vbaRes.code, "NOT_IMPLEMENTED");
    assert.ok(
      vbaRes.error.includes("expr.call(税込)"),
      `expected expr.call(税込) refusal, got: ${vbaRes.error}`,
    );

    console.log(
      `ok: MVP1 E2E passed (${res.svgs.length} pages SVG & PDF, ${pdf.bytes.length} bytes PDF, ${pdf.fonts} font(s) from ${fontPath}, VBA UDF explicitly refused)`,
    );
  } finally {
    db.close();
  }
} finally {
  rmSync(tmp, { recursive: true, force: true });
}
