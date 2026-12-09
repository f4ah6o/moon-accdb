///|
/// Free-form properties the normalizer kept verbatim (`extra` maps in the other IRs hold
/// the same kind of data). Unknown SaveAsText properties are never dropped.

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum Literal {
  Null
  Bool(Bool)
  Int(Int64)
  Double(Double)
  /// Currency is exact: scaled by 10^4, like the SQLite column (ADR schema type map).
  Currency(Int64)
  Text(String)
  /// `#2026/12/08#` normalized to ISO-8601.
  Date(String)
}

///|
/// An Access expression. `raw` is always kept; `ast` is `None` until the expression
/// compiler (MVP1-2) fills it, so a consumer can always fall back to the source text.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ExprText {
  raw : String
  ast : Expr?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum Expr {
  Lit(Literal)
  /// `[T].[F]` style dotted path.
  Ident(Array[String])
  /// `[Forms]![F]![c]` bang path. Kept distinct from `Ident` because it is what marks
  /// a query parameter that must be bound from a form control.
  BangRef(Array[String])
  Call(name~ : String, args~ : Array[Expr])
  Unary(op~ : String, Expr)
  Binary(op~ : String, Expr, Expr)
  Param(name~ : String)
}

///|
pub fn ExprText::raw_only(raw : String) -> ExprText {
  { raw, ast: None, }
}
