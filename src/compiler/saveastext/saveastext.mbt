///|
/// Parse a SaveAsText `Begin ... End` document into a report IR (MVP1).
pub fn parse_report(
  _text : String,
  file~ : String,
) -> @report.ReportIr raise @common.IrError {
  raise @common.NotImplemented(feature="saveastext.parse_report(\{file})")
}

///|
pub fn parse_form(
  _text : String,
  file~ : String,
) -> @form.FormIr raise @common.IrError {
  raise @common.NotImplemented(feature="saveastext.parse_form(\{file})")
}
