///|
/// The IR major version. A reader must reject a file whose `ir_version` differs
/// (ADR-0001): the IR is the contract between every stage, so a silent mismatch would
/// turn into a wrong report instead of a refusal.
pub const IR_VERSION : Int32 = 1

///|
/// Canonical length unit: points. 1 pt = 20 twips exactly, so a SaveAsText twips value
/// converts without rounding (0.05 pt steps) and converts back (ADR-0006). mm would not:
/// 25.4/1440 does not terminate.
#derive(Eq, Debug)
pub(all) struct Pt(Double)

///|
/// A bare JSON number on the wire (the derived form would be `["Pt", 12.5]`).
pub impl ToJson for Pt with fn to_json(self) {
  let Pt(v) = self
  ToJson::to_json(v)
}

///|
pub impl @json.FromJson for Pt with fn from_json(json, ctx) {
  Pt(@json.FromJson::from_json(json, ctx))
}

///|
pub fn Pt::from_twips(twips : Int32) -> Pt {
  Pt(twips.to_double() / 20.0)
}

///|
pub fn Pt::to_twips(self : Pt) -> Int32 {
  let Pt(v) = self
  (v * 20.0).round().to_int()
}

///|
pub fn Pt::to_mm(self : Pt) -> Double {
  let Pt(v) = self
  v * 25.4 / 72.0
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct Rect {
  left : Pt
  top : Pt
  width : Pt
  height : Pt
}

///|
/// Access stores colours as a BGR long; the IR keeps RGB bytes as ints.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct Color {
  r : Int32
  g : Int32
  b : Int32
}

///|
pub fn Color::from_access_long(v : Int32) -> Color {
  { r: v & 0xFF, g: (v >> 8) & 0xFF, b: (v >> 16) & 0xFF, }
}

///|
pub fn Color::to_access_long(self : Color) -> Int32 {
  self.r | (self.g << 8) | (self.b << 16)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct FontSpec {
  family : String
  size_pt : Double
  weight : Int32
  italic : Bool
  underline : Bool
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct SourceRef {
  file : String
  line : Int32
  col : Int32
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum ObjectKind {
  Table
  Query
  Form
  Report
  Module
  Macro
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ObjectRef {
  kind : ObjectKind
  name : String
}

///|

///|
#derive(Debug)
pub(all) suberror IrError {
  VersionMismatch(expected~ : Int32, actual~ : Int32)
  NotSupported(feature~ : String, at~ : SourceRef?)
  NotImplemented(feature~ : String)
  Invalid(String)
}

///|
/// Check a decoded file's `ir_version` before trusting any other field.
pub fn check_version(actual : Int32) -> Unit raise IrError {
  if actual != IR_VERSION {
    raise VersionMismatch(expected=IR_VERSION, actual~)
  }
}
