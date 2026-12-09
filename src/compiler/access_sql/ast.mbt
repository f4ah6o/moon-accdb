///|
priv enum SqlExpr {
  LitStr(String)
  LitDate(String)
  LitNum(String)
  LitBool(Bool)
  LitNull
  ColRef(Array[String])
  BangRef(Array[String])
  Star(String?)
  Call(String, Array[SqlExpr])
  Unary(String, SqlExpr)
  Binary(String, SqlExpr, SqlExpr)
  IsNull(SqlExpr, Bool) // (expr, negated)
  Between(SqlExpr, SqlExpr, SqlExpr, Bool)
  InList(SqlExpr, Array[SqlExpr], Bool)
  Paren(SqlExpr)
}

///|
priv struct SelectItem {
  expr : SqlExpr
  alias_name : String?
  raw_expr : String
}

///|
priv enum JoinKind {
  Inner
  Left
  Right
}

///|
priv enum TableRef {
  Table(String, String?)
  Join(JoinKind, TableRef, TableRef, SqlExpr)
  Paren(TableRef)
}

///|
priv struct OrderItem {
  expr : SqlExpr
  desc : Bool
}

///|
priv struct SelectStmt {
  distinct : Bool
  top : Int32?
  items : Array[SelectItem]
  from : TableRef?
  where_clause : SqlExpr?
  group_by : Array[SqlExpr]
  having : SqlExpr?
  order_by : Array[OrderItem]
}

///|
priv struct CrosstabStmt {
  aggregate : String
  value_raw : String
  select : SelectStmt
  pivot_expr : SqlExpr
  pivot_raw : String
  fixed_columns : Array[String]?
}
