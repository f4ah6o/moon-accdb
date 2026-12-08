# `.baccdb` container

A ZIP; unpacked into an OPFS directory by the browser. Everything except the database is readable
JSON/text so it can be validated and diffed.

```
app.baccdb
├── manifest.json                 # Manifest (src/baccdb/manifest.mbt)
├── db/schema.json                # SchemaIr
├── db/data.sqlite                # initial data, Phase 1
├── queries/<name>.query.json     # QueryIr
├── reports/<name>.report.json    # ReportIr
├── forms/<name>.form.json        # FormIr
├── vba/ir.json                   # VbaIr
├── vba/exports.json              # VbaExports (Public functions callable from SQL/expressions)
└── assets/                       # images, logos
```

- `manifest.format` is `"baccdb"`; `format_version` and every file's `ir_version` must equal the
  reader's major version, otherwise the reader refuses (no best-effort decode).
- Object names become file names through `escape_object_name`: `/ \ : * ? " < > | %` are written
  `%XX`; everything else, including Japanese, is kept. The mapping is reversible (tested).
- Display lists are produced at run time and are not stored in the package; they are specified in
  `docs/ir/README.md` for the golden tests.
- Schemas: `schemas/*.schema.json`. They are generated and drift-checked in CI.
