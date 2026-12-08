///|
/// Access serial value to ISO-8601 (MVP1). Declared now so the type map in
/// docs/ir/schema.md has one owner; it refuses instead of guessing.
pub fn serial_to_iso(_serial : Double) -> String raise @common.IrError {
  raise @common.NotImplemented(feature="datetime.serial_to_iso")
}

///|
pub fn iso_to_serial(_iso : String) -> Double raise @common.IrError {
  raise @common.NotImplemented(feature="datetime.iso_to_serial")
}
