///|
test "MemoryDataSource returns registered result sets and records bound params" {
  let ds = MemoryDataSource::new()
  let rs : @datasource.ResultSet = {
    columns: [{ name: "ID", declared_type: Some("INTEGER"), }],
    rows: [[Int(1L)], [Int(2L)]],
  }
  ds.register("SELECT * FROM \"T\"", rs)
  let got = @datasource.DataSource::query(ds, "SELECT * FROM \"T\"", [
    Text("2026-11-01"),
  ])
  assert_eq(got.rows.length(), 2)
  assert_eq(ds.last_bound_params(), [Text("2026-11-01")])
}
