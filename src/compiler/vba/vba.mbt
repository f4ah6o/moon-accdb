///|
/// VBA source to IR (MVP2).
pub fn parse_module(
  _source : String,
  name~ : String,
  kind~ : @irvba.ModuleKind,
) -> @irvba.VbaModuleIr raise @common.IrError {
  ignore(kind)
  raise @common.NotImplemented(feature="vba.parse_module(\{name})")
}
