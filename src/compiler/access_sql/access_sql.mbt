///|
/// Access SQL to SQLite / PostgreSQL (MVP1).
pub fn compile(
  _sql : String,
  name~ : String,
  dialect~ : @datasource.SqlDialect,
) -> @query.QueryIr raise @common.IrError {
  ignore(dialect)
  raise @common.NotImplemented(feature="access_sql.compile(\{name})")
}
