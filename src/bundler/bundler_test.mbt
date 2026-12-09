///|
test "compile_raw_dump compiles schema, query, report and packs .baccdb ZIP" {
  let raw_schema =
    #|{"raw_version":1,"tables":[{"name":"T_商品","connect":null,"source_table":null,"columns":[{"name":"商品ID","dao_type":4,"size":null,"attributes":16,"required":true,"allow_zero_length":false,"default_value":null,"validation_rule":null,"ordinal":0},{"name":"商品名","dao_type":10,"size":80,"attributes":0,"required":true,"allow_zero_length":false,"default_value":null,"validation_rule":null,"ordinal":1},{"name":"単価","dao_type":5,"size":null,"attributes":0,"required":false,"allow_zero_length":false,"default_value":null,"validation_rule":null,"ordinal":2}],"indexes":[{"name":"PrimaryKey","fields":[["商品ID",false]],"primary":true,"unique":true}]}],"relations":[]}
  let raw_report =
    #|Version =21
    #|Begin Report
    #|    Width =7200
    #|    RecordSource ="Q_商品"
    #|    Begin
    #|        Begin Section
    #|            Height =360
    #|            Name ="詳細"
    #|            Begin
    #|                Begin TextBox
    #|                    Left =0
    #|                    Top =0
    #|                    Width =2400
    #|                    Height =300
    #|                    Name ="商品名"
    #|                    ControlSource ="商品名"
    #|                End
    #|            End
    #|        End
    #|    End
    #|End
  let input : RawDumpInput = {
    app_name: "demo",
    accdb_file: "demo.accdb",
    schema_json: raw_schema,
    data_jsonl: {
      "T_商品": "{\"商品ID\":1,\"商品名\":\"ボルト\",\"単価\":\"120.0000\"}\n",
    },
    queries_sql: {
      "Q_商品": "SELECT T_商品.商品名, T_商品.単価 FROM T_商品;",
    },
    reports_txt: { "R_商品": raw_report },
  }
  let compiled = compile_raw_dump(input)
  assert_eq(compiled.sqlite_ddl.length(), 1)
  assert_eq(compiled.sqlite_inserts.length(), 1)
  assert_eq(compiled.sqlite_inserts[0].params, [
    Int(1L),
    Text("ボルト"),
    Currency(1200000L),
  ])
  let fake_db = Bytes::from_array([b'S', b'Q', b'L'])
  let zip = pack_baccdb(compiled, fake_db)
  let unpacked = @baccdb.Package::from_zip(zip)
  assert_eq(unpacked.manifest.app_name, "demo")
  assert_true(unpacked.queries.contains("Q_商品"))
  assert_true(unpacked.reports.contains("R_商品"))
  assert_eq(unpacked.sqlite_bytes, Some(fake_db))
}
