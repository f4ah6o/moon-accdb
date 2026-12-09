# Roadmap

Vertical slices: one real report in the browser as early as possible.

## Phase 0 (done — PR #1)
IR types, JSON Schemas, `.baccdb` layout, DataSource trait, stubs that refuse by name, synthetic
fixtures with hand-written expected IR, CI.

## MVP 1: a report in the browser (done — this branch)
1. `extractor/export_accdb.ps1`: SaveAsText + DAO to `raw_dump` (contract in `schemas/raw`).
   **Unverified on Windows/Access — validate against a real `.accdb` first.**
2. `compiler/schema` + `datasource/datetime`: DAO type codes & relation attributes -> `SchemaIr` +
   SQLite DDL + exact Currency (×10^4) JSONL inserts + Access serial date conversion.
3. `compiler/saveastext`: `Begin ... End` parser, `PrtMip` 28-byte margins, twips->pt, flatten to `ReportIr`.
4. `compiler/access_sql`: SELECT/JOIN/WHERE/ORDER, `IIf`, `TOP`, `#date#`, `[]` identifiers, form
   references to `:param_N`, and `TRANSFORM ... PIVOT` -> `CrosstabIr`.
5. `baccdb` pure-MoonBit ZIP + `bundler` + `scripts/build_baccdb.mjs` (`db/data.sqlite`).
6. `runtime/layout`: 2-pass ReportHeader/PageHeader/Detail/PageFooter/ReportFooter + pagination +
   `[Page]/[Pages]` + Currency formatting; explicit `NotImplemented` refusal on groups & VBA UDFs.
7. `render/svg`, `render/pdf_bdf` (`bdf.mbt/plugin/diagram-bdf` + `bdf.mbt/pdf` Japanese PDF),
   `web/` browser viewer + Web Worker (`@sqlite.org/sqlite-wasm` OPFS SAH Pool).
8. Golden + E2E tests: all 5 golden IRs match; `R_受注一覧` previews across 2 pages & exports PDF;
   `R_受注明細書` explicitly refuses `expr.call(税込)`.

## MVP 2: queries and VBA
SQLite UDF bridge, Access built-ins, VBA parser and minimal VM (statement AST, version bump),
dependency graph and `audit_report.json`, grouping/aggregation/CanGrow, `OnFormat`.

## MVP 3: forms, editing, externalisation
Form renderer, `DoCmd`/`Me` bindings, OPFS persistence, `RemoteSqlAdapter`, PostgreSQL DDL and
low-code definition generators.
