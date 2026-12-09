# ADR-0002: Synchronous DataSource, suspension in the VM
Status: accepted. `DataSource` is synchronous (`query/exec/begin/commit/rollback`) so Phase 1
SQLite in a Worker reproduces VBA synchronous DAO. A Phase 2 remote adapter is asynchronous in a
browser; the VM treats UI dialogs and remote DB calls alike as `HostCall` effects (suspend, then
`Resume`) so the trait does not change. Open: the VM stepping model is fixed in MVP2.
