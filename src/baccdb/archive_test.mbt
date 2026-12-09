///|
test "baccdb package ZIP round-trips Japanese names and binary sqlite bytes" {
  let manifest : Manifest = {
    format: "baccdb",
    format_version: 1,
    app_name: "sample_orders",
    source: {
      accdb_file: "sample_orders.accdb",
      extractor: "export_accdb.ps1",
      extractor_version: "0.1.0",
    },
    startup: Some({ kind: Report, name: "R_受注一覧", }),
    datasource: SqliteOpfs(db_path=SQLITE_PATH),
    objects: [
      { kind: Query, name: "Q_受注明細", },
      { kind: Report, name: "R_受注一覧", },
    ],
    assets: [],
  }
  let schema : @schema.SchemaIr = { ir_version: 1, tables: [], relations: [], }
  let q : @query.QueryIr = {
    ir_version: 1,
    name: "Q_受注明細",
    kind: Select,
    raw_sql: "SELECT 1;",
    sqlite_sql: Some("SELECT 1"),
    postgres_sql: None,
    params: [],
    dependencies: [],
    functions_used: [],
    crosstab: None,
    status: Compiled,
  }
  let fake_sqlite = Bytes::from_array([
    b'S', b'Q', b'L', b'i', b't', b'e', b' ', b'f', b'o', b'r', b'm', b'a', b't',
    b' ', b'3', b'\x00',
  ])
  let pkg : Package = {
    manifest,
    schema,
    queries: { "Q_受注明細": q },
    reports: {},
    forms: {},
    vba_ir: None,
    vba_exports: None,
    sqlite_bytes: Some(fake_sqlite),
    assets: { "logo.bin": Bytes::from_array([b'\x01', b'\x02']) },
  }
  let zip_bytes = pkg.to_zip()
  // ZIP local file header magic `PK\x03\x04`
  assert_eq(zip_bytes[0], b'P')
  assert_eq(zip_bytes[1], b'K')
  let back = Package::from_zip(zip_bytes)
  assert_eq(back.manifest, manifest)
  assert_eq(back.schema, schema)
  assert_eq(back.queries.get("Q_受注明細"), Some(q))
  assert_eq(back.sqlite_bytes, Some(fake_sqlite))
  assert_eq(
    back.assets.get("logo.bin"),
    Some(Bytes::from_array([b'\x01', b'\x02'])),
  )
}
