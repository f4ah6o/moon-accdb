///|
/// DisplayList to PDF through f4ah6o/bdf (BDF display list + export/pdf). The dependency
/// is added in MVP1; Phase 0 fixes only the signature (ADR-0004).
pub fn to_pdf(_list : @display.DisplayList) -> Bytes raise @common.IrError {
  raise @common.NotImplemented(feature="render.pdf_bdf")
}
