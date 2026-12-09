///|
test "page_to_svg renders text, line, rect with XML escaping and alignment" {
  let page : @display.DisplayPage = {
    number: 1,
    width: @common.Pt(595.28),
    height: @common.Pt(841.89),
    commands: [
      Rect(
        rect={
          left: @common.Pt(10.0),
          top: @common.Pt(10.0),
          width: @common.Pt(100.0),
          height: @common.Pt(20.0),
        },
        fill=Some({ r: 240, g: 240, b: 240, }),
        stroke=Some({ r: 0, g: 0, b: 0, }),
        stroke_width=@common.Pt(0.5),
      ),
      Line(
        x1=@common.Pt(10.0),
        y1=@common.Pt(40.0),
        x2=@common.Pt(500.0),
        y2=@common.Pt(40.0),
        width=@common.Pt(1.0),
        color={ r: 0, g: 0, b: 0, },
        dash=[4.0, 2.0],
      ),
      Text(
        rect={
          left: @common.Pt(10.0),
          top: @common.Pt(12.0),
          width: @common.Pt(100.0),
          height: @common.Pt(16.0),
        },
        text="A & B <受注明細>",
        font={
          family: "MS Pゴシック",
          size_pt: 12.0,
          weight: 700,
          italic: false,
          underline: false,
        },
        color={ r: 0, g: 0, b: 0, },
        align="Right",
        valign="Top",
        clip=true,
      ),
    ],
  }
  let svg = page_to_svg(page)
  assert_true(svg.has_prefix("<svg xmlns=\"http://www.w3.org/2000/svg\""))
  assert_true(svg.contains("A &amp; B &lt;受注明細&gt;"))
  assert_true(svg.contains("text-anchor=\"end\""))
  assert_true(svg.contains("stroke-dasharray=\"4,2\""))
  assert_true(svg.contains("<clipPath id=\"p1c0\">"))
}
