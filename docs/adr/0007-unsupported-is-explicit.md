# ADR-0007: Unsupported is explicit
Status: accepted. A construct the compiler does not handle returns `NotSupported(feature)` or
`NotImplemented(feature)` and appears in the audit. It never produces a plausible wrong value.
Stubs in Phase 0 are tested to refuse by name.
