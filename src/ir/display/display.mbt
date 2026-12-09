///|
/// Absolute drawing commands, origin top-left, unit pt. SVG preview and PDF output both
/// consume only this, which is what makes preview and print identical.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum DrawCommand {
  Text(
    rect~ : @common.Rect,
    text~ : String,
    font~ : @common.FontSpec,
    color~ : @common.Color,
    align~ : String,
    valign~ : String,
    clip~ : Bool,
  )
  Line(
    x1~ : @common.Pt,
    y1~ : @common.Pt,
    x2~ : @common.Pt,
    y2~ : @common.Pt,
    width~ : @common.Pt,
    color~ : @common.Color,
    dash~ : Array[Double],
  )
  Rect(
    rect~ : @common.Rect,
    fill~ : @common.Color?,
    stroke~ : @common.Color?,
    stroke_width~ : @common.Pt,
  )
  Image(rect~ : @common.Rect, asset~ : String, fit~ : String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct DisplayPage {
  number : Int32
  width : @common.Pt
  height : @common.Pt
  commands : Array[DrawCommand]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct DisplayList {
  ir_version : Int32
  report : String
  pages : Array[DisplayPage]
  fonts : Array[String]
}
