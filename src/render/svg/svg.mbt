///|
pub fn page_to_svg(
  _page : @display.DisplayPage,
) -> String raise @common.IrError {
  raise @common.NotImplemented(feature="render.svg")
}
