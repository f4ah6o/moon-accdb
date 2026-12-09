///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum FormView {
  Single
  Continuous
  Datasheet
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum FormControlType {
  Label
  TextBox
  CheckBox
  ComboBox(row_source~ : String, bound_column~ : Int32, column_count~ : Int32)
  ListBox(row_source~ : String, bound_column~ : Int32, column_count~ : Int32)
  CommandButton
  OptionGroup
  SubForm(source_object~ : String, link_master~ : String, link_child~ : String)
  TabControl
  TabPage
  Image
  Line
  Rectangle
  Unknown(String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct FormControlIr {
  name : String
  control_type : FormControlType
  rect : @common.Rect
  control_source : @expr.ExprText?
  caption : String?
  font : @common.FontSpec?
  visible : Bool
  enabled : Bool
  events : Array[@report.EventBinding]
  extra : Map[String, String]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct FormIr {
  ir_version : Int32
  name : String
  record_source : String
  default_view : FormView
  allow_edits : Bool
  allow_additions : Bool
  allow_deletions : Bool
  width : @common.Pt
  controls : Array[FormControlIr]
  code_behind : String?
  source : @common.SourceRef
  extra : Map[String, String]
}
