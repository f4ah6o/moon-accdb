///|
/// Suspendable VBA VM (MVP2). Suspends on a HostCall and continues on Resume.
pub fn start(entry~ : String) -> Unit raise @common.IrError {
  raise @common.NotImplemented(feature="vm.start(\{entry})")
}
