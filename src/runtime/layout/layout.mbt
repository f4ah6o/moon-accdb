///|
/// Band/page layout of a report into a display list (MVP1).
pub fn layout(
  report : @report.ReportIr,
  _ds : &@datasource.DataSource,
) -> @display.DisplayList raise @common.IrError {
  raise @common.NotImplemented(feature="layout(\{report.name})")
}
