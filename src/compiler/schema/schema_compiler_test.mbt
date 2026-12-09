///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "parse_currency_scaled is exact without Double" {
  assert_eq(parse_currency_scaled("0"), 0L)
  assert_eq(parse_currency_scaled("1200.0000"), 12000000L)
  assert_eq(parse_currency_scaled("45.5"), 455000L)
  assert_eq(parse_currency_scaled("-0.0001"), -1L)
  assert_eq(parse_currency_scaled("922337203685477.5807"), 9223372036854775807L)
  assert_true(
    attempt(() => parse_currency_scaled("1.00005")) is Err(@common.Invalid(_)),
  )
}

///|
test "compile_raw_schema maps DAO types, AutoNumber, linked tables and relations" {
  let raw =
    #|{
    #|  "raw_version": 1,
    #|  "tables": [
    #|    {
    #|      "name": "T_商品",
    #|      "connect": null,
    #|      "source_table": null,
    #|      "columns": [
    #|        {"name": "商品ID", "dao_type": 4, "size": null, "attributes": 16, "required": true, "allow_zero_length": false, "default_value": null, "validation_rule": null, "ordinal": 0},
    #|        {"name": "商品名", "dao_type": 10, "size": 80, "attributes": 0, "required": true, "allow_zero_length": false, "default_value": null, "validation_rule": null, "ordinal": 1},
    #|        {"name": "単価", "dao_type": 5, "size": null, "attributes": 0, "required": false, "allow_zero_length": false, "default_value": "0", "validation_rule": null, "ordinal": 2}
    #|      ],
    #|      "indexes": [{"name": "PrimaryKey", "fields": [["商品ID", false]], "primary": true, "unique": true}]
    #|    },
    #|    {
    #|      "name": "L_外部",
    #|      "connect": "ODBC;DSN=erp;",
    #|      "source_table": "dbo.staff",
    #|      "columns": [{"name": "ID", "dao_type": 4, "size": null, "attributes": 0, "required": false, "allow_zero_length": false, "default_value": null, "validation_rule": null, "ordinal": 0}],
    #|      "indexes": []
    #|    }
    #|  ],
    #|  "relations": [
    #|    {"name": "R1", "table": "T_商品", "foreign_table": "L_外部", "fields": [["商品ID", "ID"]], "attributes": 2},
    #|    {"name": "R2", "table": "T_商品", "foreign_table": "L_外部", "fields": [["商品ID", "ID"]], "attributes": 4096}
    #|  ]
    #|}
  let ir = compile_raw_schema(raw)
  assert_eq(ir.ir_version, 1)
  assert_eq(ir.tables.length(), 2)
  assert_eq(ir.tables[0].columns[0].access_type, AutoNumber)
  assert_eq(ir.tables[0].columns[0].sqlite_type, "INTEGER PRIMARY KEY")
  assert_eq(ir.tables[0].columns[2].access_type, Currency)
  assert_eq(ir.tables[0].columns[2].sqlite_type, "INTEGER")
  assert_true(
    ir.tables[1].link
    is Some({ connect: "ODBC;DSN=erp;", source_table: "dbo.staff", }),
  )
  assert_eq(ir.relations[0].enforce, false)
  assert_eq(ir.relations[1].enforce, true)
  assert_eq(ir.relations[1].cascade_delete, true)
  let ddl = to_sqlite_ddl(ir)
  // Linked table is skipped from local SQLite DDL.
  assert_eq(ddl.length(), 1)
  assert_eq(
    ddl[0],
    "CREATE TABLE \"T_商品\" (\"商品ID\" INTEGER PRIMARY KEY, \"商品名\" TEXT NOT NULL, \"単価\" INTEGER);",
  )
  let row = @json.parse(
    "{\"商品ID\":1,\"商品名\":\"ボルトM8\",\"単価\":\"120.5000\"}",
  )
  let (ins_sql, vals) = jsonl_row_to_insert(ir.tables[0], row)
  assert_eq(
    ins_sql, "INSERT INTO \"T_商品\" (\"商品ID\", \"商品名\", \"単価\") VALUES (?, ?, ?);",
  )
  assert_eq(vals, [Int(1L), Text("ボルトM8"), Currency(1205000L)])
}

///|
test "unknown DAO type is refused by name" {
  let raw =
    #|{"raw_version":1,"tables":[{"name":"T","connect":null,"source_table":null,"columns":[{"name":"X","dao_type":999,"size":null,"attributes":0,"required":false,"allow_zero_length":false,"default_value":null,"validation_rule":null,"ordinal":0}],"indexes":[]}],"relations":[]}
  match attempt(() => compile_raw_schema(raw)) {
    Err(@common.NotSupported(feature~, ..)) =>
      assert_eq(feature, "dao_type(999)")
    _ => fail("unknown DAO type must be refused")
  }
}
