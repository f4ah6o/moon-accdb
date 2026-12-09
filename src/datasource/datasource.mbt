///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum Value {
  Null
  Bool(Bool)
  Int(Int64)
  Double(Double)
  /// Scaled by 10^4. Never a Double: that is what loses cents.
  Currency(Int64)
  Decimal(String)
  Text(String)
  /// Access serial date (days since 1899-12-30, fraction = time of day).
  Date(Double)
  Blob(Bytes)
  Guid(String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct ColumnMeta {
  name : String
  declared_type : String?
}

///|
pub(all) struct ResultSet {
  columns : Array[ColumnMeta]
  rows : Array[Array[Value]]
}

///|
pub(all) struct ExecResult {
  rows_affected : Int64
  last_insert_id : Int64?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum SqlDialect {
  Sqlite
  Postgres
}

///|
#derive(Debug)
pub(all) suberror DataError {
  Sql(code~ : String, message~ : String)
  Unsupported(String)
}

///|
/// The runtime talks to the database only through this trait (design principle: the data
/// layer is replaceable). It is synchronous so Phase 1 SQLite in a Worker (OPFS
/// SyncAccessHandle) reproduces VBA's synchronous DAO calls. A Phase 2 remote adapter
/// is asynchronous in a browser; the VM bridges that by suspending on a HostCall rather
/// than by changing this trait (ADR-0002).
pub(open) trait DataSource {
  fn dialect(Self) -> SqlDialect
  fn query(Self, String, Array[Value]) -> ResultSet raise DataError
  fn exec(Self, String, Array[Value]) -> ExecResult raise DataError
  fn begin(Self) -> Unit raise DataError
  fn commit(Self) -> Unit raise DataError
  fn rollback(Self) -> Unit raise DataError
}
