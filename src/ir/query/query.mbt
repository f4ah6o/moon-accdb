///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum QueryKind {
  Select
  Union
  Crosstab
  Append
  Update
  Delete
  MakeTable
  PassThrough
  Ddl
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum ParamSource {
  /// `[Forms]![F_search]![txtDate]`: bound from a form control at run time.
  FormRef(path~ : Array[String])
  /// A `PARAMETERS` clause entry.
  Declared(prompt~ : String)
  /// An unresolved identifier Access would prompt for.
  Prompt(prompt~ : String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct QueryParam {
  name : String
  placeholder : String
  source : ParamSource
  access_type : @schema.AccessType?
}

///|
/// TRANSFORM ... PIVOT. The column list is resolved at run time, so this is an IR of its
/// own instead of a static SQL string.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct CrosstabIr {
  row_headers : Array[@expr.ExprText]
  column_header : @expr.ExprText
  value : @expr.ExprText
  aggregate : String
  fixed_columns : Array[String]?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum CompileStatus {
  Compiled
  Unsupported(features~ : Array[String])
  Pending
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct QueryIr {
  ir_version : Int32
  name : String
  kind : QueryKind
  raw_sql : String
  sqlite_sql : String?
  postgres_sql : String?
  params : Array[QueryParam]
  dependencies : Array[@common.ObjectRef]
  /// Functions the SQL calls, so the runtime knows which UDFs to register.
  functions_used : Array[String]
  crosstab : CrosstabIr?
  status : CompileStatus
}
