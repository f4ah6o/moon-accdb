///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
fn sample_report(source_expr : String) -> @report.ReportIr {
  {
    ir_version: 1,
    name: "R_Test",
    page_mm: {
      width_mm: 210.0,
      height_mm: 60.0, // ~170 pt tall; printable ~113 pt so 5 rows of 20 pt paginate onto 2 pages
      orientation: "Portrait",
      margin_top_mm: 10.0,
      margin_right_mm: 10.0,
      margin_bottom_mm: 10.0,
      margin_left_mm: 10.0,
      body_width: @common.Pt(510.0),
    },
    record_source: "Q_Test",
    groups: [],
    sections: [
      {
        kind: PageHeader,
        name: "ページヘッダー",
        height: @common.Pt(20.0),
        can_grow: false,
        can_shrink: false,
        force_new_page: "None",
        keep_together: false,
        visible: true,
        back_color: None,
        events: [],
        extra: Map::new(),
      },
      {
        kind: Detail,
        name: "詳細",
        height: @common.Pt(20.0),
        can_grow: false,
        can_shrink: false,
        force_new_page: "None",
        keep_together: false,
        visible: true,
        back_color: None,
        events: [],
        extra: Map::new(),
      },
      {
        kind: PageFooter,
        name: "ページフッター",
        height: @common.Pt(20.0),
        can_grow: false,
        can_shrink: false,
        force_new_page: "None",
        keep_together: false,
        visible: true,
        back_color: None,
        events: [],
        extra: Map::new(),
      },
    ],
    controls: [
      {
        name: "タイトル",
        control_type: Label,
        section: "ページヘッダー",
        rect: {
          left: @common.Pt(0.0),
          top: @common.Pt(0.0),
          width: @common.Pt(200.0),
          height: @common.Pt(18.0),
        },
        control_source: None,
        caption: Some("受注明細一覧"),
        format: None,
        decimal_places: None,
        font: None,
        fore_color: None,
        back_color: None,
        text_align: None,
        border: None,
        can_grow: false,
        can_shrink: false,
        running_sum: "None",
        hide_duplicates: false,
        visible: true,
        events: [],
        extra: Map::new(),
      },
      {
        name: "金額",
        control_type: TextBox,
        section: "詳細",
        rect: {
          left: @common.Pt(0.0),
          top: @common.Pt(2.0),
          width: @common.Pt(100.0),
          height: @common.Pt(16.0),
        },
        control_source: Some(@expr.ExprText::raw_only(source_expr)),
        caption: None,
        format: Some("#,##0"),
        decimal_places: None,
        font: None,
        fore_color: None,
        back_color: None,
        text_align: Some("Right"),
        border: None,
        can_grow: false,
        can_shrink: false,
        running_sum: "None",
        hide_duplicates: false,
        visible: true,
        events: [],
        extra: Map::new(),
      },
      {
        name: "ページ",
        control_type: TextBox,
        section: "ページフッター",
        rect: {
          left: @common.Pt(200.0),
          top: @common.Pt(2.0),
          width: @common.Pt(80.0),
          height: @common.Pt(16.0),
        },
        control_source: Some(
          @expr.ExprText::raw_only("=[Page] & \"/\" & [Pages]"),
        ),
        caption: None,
        format: None,
        decimal_places: None,
        font: None,
        fore_color: None,
        back_color: None,
        text_align: Some("Center"),
        border: None,
        can_grow: false,
        can_shrink: false,
        running_sum: "None",
        hide_duplicates: false,
        visible: true,
        events: [],
        extra: Map::new(),
      },
    ],
    code_behind: None,
    source: { file: "test.txt", line: 1, col: 1, },
    extra: Map::new(),
  }
}

///|
test "layout paginates across multiple pages and resolves [Page]/[Pages] and Currency" {
  let ds = @memory.MemoryDataSource::new()
  ds.register("SELECT \"金額\" FROM \"T\" WHERE \"日付\" >= ?", {
    columns: [{ name: "金額", declared_type: Some("INTEGER"), }],
    rows: [
      [Currency(12000000L)],
      [Currency(9100000L)],
      [Currency(6000000L)],
      [Currency(455000L)],
      [Currency(100000000L)],
    ],
  })
  let q : @query.QueryIr = {
    ir_version: 1,
    name: "Q_Test",
    kind: Select,
    raw_sql: "SELECT 金額 FROM T WHERE 日付 >= [Forms]![F]![d];",
    sqlite_sql: Some(
      "SELECT \"金額\" FROM \"T\" WHERE \"日付\" >= :param_0",
    ),
    postgres_sql: None,
    params: [
      {
        name: "param_0",
        placeholder: ":param_0",
        source: FormRef(path=["Forms", "F", "d"]),
        access_type: None,
      },
    ],
    dependencies: [],
    functions_used: [],
    crosstab: None,
    status: Compiled,
  }
  let dl = layout_with_context(sample_report("金額"), { "Q_Test": q }, ds, params={
    "param_0": Text("2026-11-01"),
  })
  assert_eq(ds.last_bound_params(), [Text("2026-11-01")])
  // Printable height ~113.39pt; header 20pt + footer 20pt leaves ~73.39pt -> 3 rows/page -> 2 pages.
  assert_eq(dl.pages.length(), 2)
  assert_eq(dl.pages[0].number, 1)
  assert_eq(dl.pages[1].number, 2)
  // Check page 1 footer says "1/2" and page 2 footer says "2/2", and formatted currency "1,200" & "10,000"
  let p1_texts : Array[String] = []
  for cmd in dl.pages[0].commands {
    if cmd is Text(text~, ..) {
      p1_texts.push(text)
    }
  }
  assert_true(p1_texts.contains("1,200"))
  assert_true(p1_texts.contains("1/2"))
  let p2_texts : Array[String] = []
  for cmd in dl.pages[1].commands {
    if cmd is Text(text~, ..) {
      p2_texts.push(text)
    }
  }
  assert_true(p2_texts.contains("10,000"))
  assert_true(p2_texts.contains("2/2"))
}

///|
test "layout refuses unimplemented VBA function call by name" {
  let ds = @memory.MemoryDataSource::new()
  ds.register("SELECT * FROM \"Q_Test\"", {
    columns: [{ name: "金額", declared_type: Some("INTEGER"), }],
    rows: [[Currency(12000000L)]],
  })
  match attempt(() => layout(sample_report("=税込([金額])"), ds)) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="expr.call(税込)")
    _ => fail("VBA function call must refuse by name in MVP 1")
  }
}

///|
test "format_value formats currency without float rounding" {
  assert_eq(format_value(Currency(12000000L), Some("#,##0")), "1,200")
  assert_eq(format_value(Currency(455000L), Some("#,##0.00")), "45.50")
  assert_eq(format_value(Currency(455000L), None), "45.5")
  assert_eq(format_value(Currency(-12345600L), Some("#,##0.00")), "-1,234.56")
  assert_eq(
    format_value(Text("2026-12-08T00:00:00"), Some("yyyy/mm/dd")),
    "2026/12/08",
  )
}
