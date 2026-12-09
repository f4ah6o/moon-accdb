///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "parse_report parses SaveAsText report, twips->pt, events and unknown props" {
  let src =
    #|Version =21
    #|VersionRequired =20
    #|Begin Report
    #|    DividingLines = NotDefault
    #|    Width =10206
    #|    RecordSource ="Q_受注明細"
    #|    Caption ="受注明細書"
    #|    OnOpen ="[Event Procedure]"
    #|    Begin
    #|        Begin PageHeader
    #|            Height =720
    #|            Name ="ページヘッダー"
    #|            Begin
    #|                Begin Label
    #|                    Left =0
    #|                    Top =120
    #|                    Width =3000
    #|                    Height =360
    #|                    FontSize =14
    #|                    FontName ="MS Pゴシック"
    #|                    Name ="タイトル"
    #|                    Caption ="受注明細書"
    #|                End
    #|            End
    #|        End
    #|        Begin Section
    #|            Height =420
    #|            Name ="詳細"
    #|            OnFormat ="[Event Procedure]"
    #|            Begin
    #|                Begin TextBox
    #|                    CanGrow = NotDefault
    #|                    Left =5400
    #|                    Top =60
    #|                    Width =2880
    #|                    Height =300
    #|                    Name ="商品名"
    #|                    ControlSource ="商品名"
    #|                End
    #|                Begin TextBox
    #|                    Left =8400
    #|                    Top =60
    #|                    Width =1800
    #|                    Height =300
    #|                    Name ="税込金額"
    #|                    ControlSource ="=税込([金額])"
    #|                    Format ="#,##0"
    #|                    TextAlign =3
    #|                End
    #|            End
    #|        End
    #|        Begin PageFooter
    #|            Height =420
    #|            Name ="ページフッター"
    #|            Begin
    #|                Begin TextBox
    #|                    Left =4400
    #|                    Top =60
    #|                    Width =1440
    #|                    Height =300
    #|                    Name ="ページ"
    #|                    ControlSource ="=[Page] & ""/"" & [Pages]"
    #|                    TextAlign =2
    #|                End
    #|            End
    #|        End
    #|    End
    #|    CodeBehindForm
    #|End
  let r = parse_report(src, file="reports/R_受注明細書.txt")
  assert_eq(r.ir_version, 1)
  assert_eq(r.name, "R_受注明細書")
  assert_eq(r.record_source, "Q_受注明細")
  assert_eq(r.page_mm.body_width, @common.Pt(510.3))
  assert_eq(r.source, {
    file: "reports/R_受注明細書.txt",
    line: 3,
    col: 1,
  })
  assert_eq(r.code_behind, Some("Report_R_受注明細書"))
  assert_eq(r.sections.length(), 3)
  assert_eq(r.sections[0].kind, @report.PageHeader)
  assert_eq(r.sections[0].height, @common.Pt(36.0))
  assert_eq(r.sections[1].kind, @report.Detail)
  assert_eq(r.sections[1].events.length(), 1)
  assert_eq(r.sections[1].events[0], {
    event: "OnFormat",
    handler: @report.VbaProc(
      module_name="Report_R_受注明細書",
      proc_name="詳細_Format",
    ),
  })
  assert_eq(r.controls.length(), 4)
  assert_eq(r.controls[1].can_grow, true)
  assert_eq(r.controls[2].text_align, Some("Right"))
  assert_eq(
    r.controls[3].control_source,
    Some(@expr.ExprText::raw_only("=[Page] & \"/\" & [Pages]")),
  )
  assert_eq(r.extra.get("DividingLines"), Some("NotDefault"))
  assert_eq(r.extra.get("OnOpen"), Some("[Event Procedure]"))
}

///|
test "parse_report decodes PrtMip 28-byte binary margins" {
  // 1440 twips = 1 inch = 25.4 mm; 0x000005A0 in LE is A0 05 00 00.
  let src =
    #|Version =21
    #|Begin Report
    #|    Width =7200
    #|    PrtMip = Begin
    #|        0xa0050000 a0050000 50020000 50020000
    #|        0x01000000 00000000 00000000
    #|    End
    #|    Begin
    #|        Begin Section
    #|            Height =300
    #|            Name ="詳細"
    #|        End
    #|    End
    #|End
  let r = parse_report(src, file="R_Margin.txt")
  assert_true((r.page_mm.margin_left_mm - 25.4).abs() < 0.01)
  assert_true((r.page_mm.margin_top_mm - 25.4).abs() < 0.01)
  // 0x0250 = 592 twips = 10.4422... mm
  assert_true((r.page_mm.margin_right_mm - 592.0 * 25.4 / 1440.0).abs() < 0.01)
}

///|
test "parse_form refuses by name until MVP3" {
  match attempt(() => parse_form("Begin Form\nEnd", file="f.txt")) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="saveastext.parse_form(f.txt)")
    _ => fail("parse_form must refuse until MVP3")
  }
}
