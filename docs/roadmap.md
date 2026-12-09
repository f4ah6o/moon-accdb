# Roadmap

Vertical slices: one real report in the browser as early as possible.

## Phase 0 (this change)
IR types, JSON Schemas, `.baccdb` layout, DataSource trait, stubs that refuse by name, synthetic
fixtures with hand-written expected IR, CI.

## MVP 1: a report in the browser
1. `export_accdb.ps1`: SaveAsText + DAO to `raw_dump` (contract in `schemas/raw`). **Not run yet:
   no Windows/Access available; validate against a real `.accdb` first.**
2. `compiler/saveastext`: `Begin ... End` tokenizer, SaveAsText property names measured on a real
   dump, twips to pt, flatten to `ReportIr`.
3. `compiler/access_sql`: SELECT/JOIN/WHERE/ORDER, `IIf`, `TOP`, `#date#`, `[]` identifiers, form
   references to params.
4. `bundler` + ZIP + `db/data.sqlite`.
5. `runtime/layout`: detail + page header/footer + page breaks (groups and CanGrow in MVP2).
6. `render/svg`, `render/pdf_bdf` (decide how to depend on `f4ah6o/bdf`), web viewer + Worker.
7. Golden test: compiler output equals `fixtures/expected`, and one report previews and prints.

## MVP 2: queries and VBA
SQLite UDF bridge, Access built-ins, VBA parser and minimal VM (statement AST, version bump),
dependency graph and `audit_report.json`, grouping/aggregation/CanGrow, `OnFormat`.

## MVP 3: forms, editing, externalisation
Form renderer, `DoCmd`/`Me` bindings, OPFS persistence, `RemoteSqlAdapter`, PostgreSQL DDL and
low-code definition generators.
