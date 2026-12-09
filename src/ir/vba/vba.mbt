///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum ModuleKind {
  Standard
  Class
  FormModule(String)
  ReportModule(String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ParamIr {
  name : String
  type_name : String?
  by_ref : Bool
  optional : Bool
  default_value : String?
  param_array : Bool
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct DeclareIr {
  name : String
  library : String
  alias_name : String?
  raw : String
}

///|
/// `body` is `null` in IR version 1: the statement AST is designed together with the
/// suspendable VM in MVP2 (it decides the stepping model), then ir_version is raised.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ProcIr {
  name : String
  proc_kind : String
  visibility : String
  params : Array[ParamIr]
  return_type : String?
  span : @common.SourceRef
  body : Json?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct VbaModuleIr {
  name : String
  kind : ModuleKind
  option_explicit : Bool
  option_compare : String
  declares : Array[DeclareIr]
  procs : Array[ProcIr]
  raw_source : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct VbaIr {
  ir_version : Int32
  modules : Array[VbaModuleIr]
}

///|
/// A Public function callable from SQL or an expression, registered as a UDF.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ExportedFn {
  module_name : String
  name : String
  params : Array[ParamIr]
  return_type : String?
  callable_from : Array[String]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct VbaExports {
  ir_version : Int32
  functions : Array[ExportedFn]
}
