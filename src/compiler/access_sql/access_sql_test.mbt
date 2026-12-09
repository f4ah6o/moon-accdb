///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "compile SELECT with TOP, JOINs, IIf, #date# and FormRef" {
  let sql = "SELECT TOP 100 T_受注.受注ID, T_顧客.顧客名, T_受注.受注日, T_商品.商品名, T_受注明細.数量, T_受注明細.金額, IIf([T_受注].[出荷済], \"済\", \"未\") AS 状態\nFROM ((T_受注 INNER JOIN T_顧客 ON T_受注.顧客ID = T_顧客.顧客ID)\nINNER JOIN T_受注明細 ON T_受注.受注ID = T_受注明細.受注ID)\nINNER JOIN T_商品 ON T_受注明細.商品ID = T_商品.商品ID\nWHERE T_受注.受注日 >= [Forms]![F_検索]![txt開始日] AND T_受注.受注日 <= #2026/12/08#\nORDER BY T_受注.受注ID, T_受注明細.明細ID;\n"
  let q = compile(sql, name="Q_受注明細", dialect=Sqlite)
  assert_eq(q.kind, @query.Select)
  assert_eq(q.status, @query.Compiled)
  assert_eq(
    q.sqlite_sql,
    Some(
      "SELECT \"T_受注\".\"受注ID\", \"T_顧客\".\"顧客名\", \"T_受注\".\"受注日\", \"T_商品\".\"商品名\", \"T_受注明細\".\"数量\", \"T_受注明細\".\"金額\", CASE WHEN \"T_受注\".\"出荷済\" THEN '済' ELSE '未' END AS \"状態\" FROM ((\"T_受注\" INNER JOIN \"T_顧客\" ON \"T_受注\".\"顧客ID\" = \"T_顧客\".\"顧客ID\") INNER JOIN \"T_受注明細\" ON \"T_受注\".\"受注ID\" = \"T_受注明細\".\"受注ID\") INNER JOIN \"T_商品\" ON \"T_受注明細\".\"商品ID\" = \"T_商品\".\"商品ID\" WHERE \"T_受注\".\"受注日\" >= :param_0 AND \"T_受注\".\"受注日\" <= '2026-12-08' ORDER BY \"T_受注\".\"受注ID\", \"T_受注明細\".\"明細ID\" LIMIT 100",
    ),
  )
  assert_eq(q.params.length(), 1)
  assert_eq(q.params[0].name, "param_0")
  assert_eq(
    q.params[0].source,
    @query.FormRef(path=["Forms", "F_検索", "txt開始日"]),
  )
  assert_eq(q.dependencies.length(), 5)
  assert_eq(q.functions_used, [])
}

///|
test "compile TRANSFORM ... PIVOT produces CrosstabIr with Pending status" {
  let sql = "TRANSFORM Sum(T_受注明細.金額) AS 合計\nSELECT T_顧客.顧客名\nFROM (T_受注 INNER JOIN T_顧客 ON T_受注.顧客ID = T_顧客.顧客ID)\nINNER JOIN T_受注明細 ON T_受注.受注ID = T_受注明細.受注ID\nGROUP BY T_顧客.顧客名\nPIVOT Format(T_受注.受注日, \"yyyy-mm\");\n"
  let q = compile(sql, name="Q_月別集計", dialect=Sqlite)
  assert_eq(q.kind, @query.Crosstab)
  assert_eq(q.status, @query.Pending)
  assert_eq(q.sqlite_sql, None)
  assert_eq(q.functions_used, ["Format", "Sum"])
  assert_eq(q.dependencies.length(), 3)
  match q.crosstab {
    Some(ct) => {
      assert_eq(ct.aggregate, "Sum")
      assert_eq(ct.value, @expr.ExprText::raw_only("T_受注明細.金額"))
      assert_eq(ct.row_headers, [@expr.ExprText::raw_only("T_顧客.顧客名")])
      assert_eq(
        ct.column_header,
        @expr.ExprText::raw_only("Format(T_受注.受注日, \"yyyy-mm\")"),
      )
    }
    None => fail("expected crosstab IR")
  }
}

///|
test "unsupported dialects and statements are refused explicitly" {
  match attempt(() => compile("SELECT 1", name="q", dialect=Postgres)) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="access_sql.postgres(q)")
    _ => fail("postgres must refuse until MVP3")
  }
  let upd = compile("UPDATE T SET A = 1", name="q_upd", dialect=Sqlite)
  assert_eq(upd.status, @query.Unsupported(features=["sql.update"]))
  assert_eq(upd.sqlite_sql, None)
  assert_true(
    attempt(() => {
      compile("SELECT * FROM T WHERE D = #12/08/26#", name="q", dialect=Sqlite)
    })
    is Err(@common.NotSupported(..)),
  )
}
