# ADR-0003: SQLite on OPFS for Phase 1
Status: accepted. Official sqlite-wasm with OPFS SyncAccessHandle in a Worker; single user only
(no concurrent editing in Phase 1). A pure MoonBit in-memory adapter exists for tests. The
duckdb.mbt engine was considered and not chosen: persistence would be a separate problem.
