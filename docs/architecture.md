# Architecture

## Goal and principles

Run a legacy `.accdb` in the browser unchanged first (leave Access), then move the data to an
external DB or low-code in stages.

1. **Extraction and conversion are separate.** The undocumented Access binary is never parsed.
   Extraction (Windows, COM/DAO) stays thin and emits UTF-8 text plus data; parsers, compilers and
   the runtime are MoonBit and OS independent.
2. **IR first.** Forms, reports, queries and VBA are lowered to normalised declarative IR (JSON).
   The same IR drives browser execution and later PostgreSQL / low-code generation and audits.
3. **Replaceable data layer.** The runtime depends on the `DataSource` trait, not on SQLite.
4. **No write-back.** The `.accdb` is not written. After migration `.baccdb` (OPFS) or the external
   DB is the single source of truth.

## Stages

```mermaid
flowchart LR
  subgraph S1["Stage 1: Extractor (MVP1)"]
    PS["export_accdb.ps1"] --> RD["raw_dump/"]
  end
  subgraph S2["Stage 2: Compiler and Analyzer"]
    SAT["compiler/saveastext"] --> IR["ir/*"]
    SQL["compiler/access_sql"] --> IR
    VBA["compiler/vba"] --> IR
    DEP["analyzer/dependency"] --> AUD["ir/audit"]
    IR --> BUN["bundler"]
  end
  subgraph S3["Stage 3: Browser runtime"]
    DS["datasource"]
    LAY["runtime/layout"] --> DL["ir/display"]
    VM["runtime/vm"]
    PROTO["ir/protocol"]
  end
  RD --> SAT & SQL & VBA
  BUN --> PKG["app.baccdb"]
  PKG --> S3
  DL --> SVG["render/svg"] & PDF["render/pdf_bdf -> bdf.mbt"]
```

## Package dependency direction

Enforced by `scripts/check_pkg_deps.mjs`: an `ir/*` package imports only the packages it lists.

```mermaid
flowchart TD
  common["ir/common"] --> expr["ir/expr"]
  expr --> schema["ir/schema"]
  schema --> query["ir/query"]
  common --> report["ir/report"] --> form["ir/form"]
  common --> vba["ir/vba"] & audit["ir/audit"] & display["ir/display"]
  display --> protocol["ir/protocol"]
  common --> baccdb & datasource
```

## Thread model

Main thread: datasheet/form UI, report viewer (SVG, PDF), dialogs. Worker (MoonBit core): DataSource
adapter, expression and UDF evaluation, VBA VM, report layout. They talk through `ir/protocol`.
DB access in the Worker is synchronous (SQLite on OPFS SyncAccessHandle), which reproduces VBA's
synchronous DAO calls. UI dialogs and, in Phase 2, remote DB calls are `HostCall` effects: the VM
suspends and continues on `Resume` (ADR-0002).

## Units

The IR length unit is the point: 1 pt = 20 twips exactly (ADR-0006).
