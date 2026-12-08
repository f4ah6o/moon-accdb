///|
/// Lineage and audit over a package (MVP2).
pub fn audit(source_name~ : String) -> @audit.AuditReport raise @common.IrError {
  raise @common.NotImplemented(feature="analyzer.audit(\{source_name})")
}
