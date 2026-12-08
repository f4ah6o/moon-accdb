///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum SectionKind {
  ReportHeader
  PageHeader
  GroupHeader(level~ : Int32)
  Detail
  GroupFooter(level~ : Int32)
  PageFooter
  ReportFooter
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum Handler {
  VbaProc(module_name~ : String, proc_name~ : String)
  Expr(@expr.ExprText)
  Macro(String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct EventBinding {
  event : String
  handler : Handler
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct BorderSpec {
  style : String
  width : @common.Pt
  color : @common.Color?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct SectionIr {
  kind : SectionKind
  name : String
  height : @common.Pt
  can_grow : Bool
  can_shrink : Bool
  force_new_page : String
  keep_together : Bool
  visible : Bool
  back_color : @common.Color?
  events : Array[EventBinding]
  extra : Map[String, String]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct GroupIr {
  expr : @expr.ExprText
  descending : Bool
  group_on : String
  interval : Int32
  has_header : Bool
  has_footer : Bool
  keep_together : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum ControlType {
  Label
  TextBox
  Line
  Rectangle
  Image
  CheckBox
  SubReport
  PageBreak
  BoundObjectFrame
  Unknown(String)
}

///|
/// Controls are flat: the nested anonymous `Begin ... End` of SaveAsText is flattened and
/// each control names its `section`.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ControlIr {
  name : String
  control_type : ControlType
  section : String
  rect : @common.Rect
  control_source : @expr.ExprText?
  caption : String?
  format : String?
  decimal_places : Int32?
  font : @common.FontSpec?
  fore_color : @common.Color?
  back_color : @common.Color?
  text_align : String?
  border : BorderSpec?
  can_grow : Bool
  can_shrink : Bool
  running_sum : String
  hide_duplicates : Bool
  visible : Bool
  events : Array[EventBinding]
  extra : Map[String, String]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct PageSpec {
  width_mm : Double
  height_mm : Double
  orientation : String
  margin_top_mm : Double
  margin_right_mm : Double
  margin_bottom_mm : Double
  margin_left_mm : Double
  /// `Report.Width`, the printable width of the body.
  body_width : @common.Pt
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ReportIr {
  ir_version : Int32
  name : String
  page_mm : PageSpec
  record_source : String
  groups : Array[GroupIr]
  sections : Array[SectionIr]
  controls : Array[ControlIr]
  code_behind : String?
  source : @common.SourceRef
  extra : Map[String, String]
}
