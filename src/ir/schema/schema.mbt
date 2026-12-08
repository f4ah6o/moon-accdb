///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum AccessType {
  Text(size~ : Int32)
  Memo
  Byte
  Integer
  Long
  Single
  Double
  Currency
  Decimal(precision~ : Int32, scale~ : Int32)
  DateTime
  YesNo
  AutoNumber
  Guid
  OleObject
  Attachment
  Hyperlink
  Calculated(expr~ : @expr.ExprText)
  MultiValue(of~ : AccessType)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ColumnDef {
  name : String
  access_type : AccessType
  /// Filled by the compiler from the type map in docs/ir/schema.md.
  sqlite_type : String
  required : Bool
  allow_zero_length : Bool
  default_value : @expr.ExprText?
  validation_rule : @expr.ExprText?
  caption : String?
  description : String?
  ordinal : Int32
  extra : Map[String, String]
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct IndexColumn {
  column : String
  descending : Bool
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct IndexDef {
  name : String
  columns : Array[IndexColumn]
  primary : Bool
  unique : Bool
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct FieldPair {
  field : String
  foreign_field : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct RelationDef {
  name : String
  table : String
  foreign_table : String
  fields : Array[FieldPair]
  enforce : Bool
  cascade_update : Bool
  cascade_delete : Bool
}

///|
/// A linked table. The connect string is kept so the audit can show external ODBC and
/// other-.accdb dependencies; the browser build maps it to the merged SQLite or an adapter.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct LinkInfo {
  connect : String
  source_table : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct TableDef {
  name : String
  columns : Array[ColumnDef]
  indexes : Array[IndexDef]
  link : LinkInfo?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct SchemaIr {
  ir_version : Int32
  tables : Array[TableDef]
  relations : Array[RelationDef]
}
