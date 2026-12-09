///|
/// Pure MoonBit in-memory `DataSource` for unit testing the report layout engine across
/// `js`, `wasm-gc`, and `native` without an external SQLite runtime.
pub struct MemoryDataSource {
  queries : Map[String, @datasource.ResultSet]
  last_params : Ref[Array[@datasource.Value]]
  mut in_tx : Bool
}

///|
pub fn MemoryDataSource::new() -> MemoryDataSource {
  { queries: Map::new(), last_params: { val: [], }, in_tx: false, }
}

///|
/// Register a `ResultSet` to be returned when `query` is called with `sql`.
pub fn MemoryDataSource::register(
  self : MemoryDataSource,
  sql : String,
  rs : @datasource.ResultSet,
) -> Unit {
  self.queries[sql] = rs
}

///|
/// Return the bound parameter array passed to the most recent `query` call.
pub fn MemoryDataSource::last_bound_params(
  self : MemoryDataSource,
) -> Array[@datasource.Value] {
  self.last_params.val
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn dialect(_self) {
  @datasource.Sqlite
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn query(
  self,
  sql,
  params,
) {
  self.last_params.val = params
  match self.queries.get(sql) {
    Some(rs) => rs
    None =>
      raise @datasource.Sql(
        code="MEMORY_NOT_FOUND",
        message="MemoryDataSource: no registered result for SQL: \{sql}",
      )
  }
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn exec(
  _self,
  sql,
  _params,
) {
  raise @datasource.Unsupported("MemoryDataSource.exec(\{sql})")
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn begin(self) {
  self.in_tx = true
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn commit(self) {
  self.in_tx = false
}

///|
pub impl @datasource.DataSource for MemoryDataSource with fn rollback(self) {
  self.in_tx = false
}
