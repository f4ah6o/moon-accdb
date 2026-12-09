///|
test "to_bdf_diagram_json converts DisplayList pages and primitives" {
  let dl : @display.DisplayList = {
    ir_version: 1,
    report: "R_受注一覧",
    fonts: ["MS Pゴシック"],
    pages: [
      {
        number: 1,
        width: @common.Pt(595.28),
        height: @common.Pt(841.89),
        commands: [
          Line(
            x1=@common.Pt(28.35),
            y1=@common.Pt(80.0),
            x2=@common.Pt(538.65),
            y2=@common.Pt(80.0),
            width=@common.Pt(1.0),
            color={ r: 0, g: 0, b: 0, },
            dash=[],
          ),
          Text(
            rect={
              left: @common.Pt(28.35),
              top: @common.Pt(30.0),
              width: @common.Pt(200.0),
              height: @common.Pt(20.0),
            },
            text="受注明細一覧表",
            font={
              family: "MS Pゴシック",
              size_pt: 16.0,
              weight: 700,
              italic: false,
              underline: false,
            },
            color={ r: 0, g: 0, b: 0, },
            align="Left",
            valign="Top",
            clip=true,
          ),
        ],
      },
    ],
  }
  let j = to_bdf_diagram_json(dl)
  match j {
    Object(root) => {
      assert_eq(root.get("source"), Some(Json::string("moon-accdb")))
      assert_eq(root.get("title"), Some(Json::string("R_受注一覧")))
      match root.get("pages") {
        Some(Array(pages)) => assert_eq(pages.length(), 1)
        _ => fail("expected pages array")
      }
    }
    _ => fail("expected root object")
  }
}
