///|
/// Raw SaveAsText value before semantic normalization.
#derive(Eq, Debug)
pub(all) enum SatValue {
  Str(String)
  Num(String)
  Ident(String)
  Binary(Bytes)
}

///|
/// A `Begin [Tag] ... End` block in a SaveAsText file.
#derive(Eq, Debug)
pub(all) struct SatBlock {
  tag : String?
  props : Array[(String, SatValue)]
  children : Array[SatBlock]
  source : @common.SourceRef
}

///|
/// Parsed SaveAsText file: top-level header properties (`Version`, `VersionRequired`),
/// root `Begin ... End` blocks, and optional VBA code after `CodeBehindForm`.
#derive(Eq, Debug)
pub(all) struct SatDocument {
  props : Array[(String, SatValue)]
  blocks : Array[SatBlock]
  has_code_behind : Bool
  code_behind_source : String?
}
