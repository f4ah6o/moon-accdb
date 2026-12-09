///|
fn pt_val(p : @common.Pt) -> Double {
  let @common.Pt(v) = p
  v
}

///|
fn fmt_num(v : Double) -> String {
  // Round to 2 decimal places for clean, deterministic SVG coordinates.
  let scaled = (v * 100.0).round().to_int64()
  let neg = scaled < 0L
  let abs_v = if neg { -scaled } else { scaled }
  let whole = abs_v / 100L
  let frac = (abs_v % 100L).to_int()
  let sign = if neg && abs_v != 0L { "-" } else { "" }
  if frac == 0 {
    "\{sign}\{whole}"
  } else if frac % 10 == 0 {
    let d = frac / 10
    "\{sign}\{whole}.\{d}"
  } else if frac < 10 {
    "\{sign}\{whole}.0\{frac}"
  } else {
    "\{sign}\{whole}.\{frac}"
  }
}

///|
fn hex_byte(n : Int32) -> String {
  let hex = "0123456789abcdef"
  let hi = Int32::unsafe_to_char(hex[(n >> 4) & 0xF].to_int())
  let lo = Int32::unsafe_to_char(hex[n & 0xF].to_int())
  let sb = StringBuilder()
  sb.write_char(hi)
  sb.write_char(lo)
  sb.to_string()
}

///|
fn color_hex(c : @common.Color) -> String {
  "#\{hex_byte(c.r)}\{hex_byte(c.g)}\{hex_byte(c.b)}"
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&#39;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Render one `DisplayPage` into a standalone SVG document (origin top-left, unit pt).
pub fn page_to_svg(page : @display.DisplayPage) -> String raise @common.IrError {
  let w = fmt_num(pt_val(page.width))
  let h = fmt_num(pt_val(page.height))
  let defs = StringBuilder()
  let body = StringBuilder()
  let mut clip_id = 0
  for cmd in page.commands {
    match cmd {
      Rect(rect~, fill~, stroke~, stroke_width~) => {
        let rx = fmt_num(pt_val(rect.left))
        let ry = fmt_num(pt_val(rect.top))
        let rw = fmt_num(pt_val(rect.width))
        let rh = fmt_num(pt_val(rect.height))
        let fill_attr = match fill {
          Some(c) => color_hex(c)
          None => "none"
        }
        let stroke_attr = match stroke {
          Some(c) => color_hex(c)
          None => "none"
        }
        let sw = fmt_num(pt_val(stroke_width))
        body.write_string(
          "  <rect x=\"\{rx}\" y=\"\{ry}\" width=\"\{rw}\" height=\"\{rh}\" fill=\"\{fill_attr}\" stroke=\"\{stroke_attr}\" stroke-width=\"\{sw}\"/>\n",
        )
      }
      Line(x1~, y1~, x2~, y2~, width~, color~, dash~) => {
        let sx1 = fmt_num(pt_val(x1))
        let sy1 = fmt_num(pt_val(y1))
        let sx2 = fmt_num(pt_val(x2))
        let sy2 = fmt_num(pt_val(y2))
        let sw = fmt_num(pt_val(width))
        let sc = color_hex(color)
        let dash_attr = if dash.length() > 0 {
          let parts = dash.map(fmt_num).join(",")
          " stroke-dasharray=\"\{parts}\""
        } else {
          ""
        }
        body.write_string(
          "  <line x1=\"\{sx1}\" y1=\"\{sy1}\" x2=\"\{sx2}\" y2=\"\{sy2}\" stroke=\"\{sc}\" stroke-width=\"\{sw}\"\{dash_attr}/>\n",
        )
      }
      Text(rect~, text~, font~, color~, align~, valign~, clip~) => {
        let left = pt_val(rect.left)
        let top = pt_val(rect.top)
        let rw = pt_val(rect.width)
        let rh = pt_val(rect.height)
        let (x, anchor) = match align {
          "Center" => (left + rw / 2.0, "middle")
          "Right" => (left + rw, "end")
          _ => (left, "start")
        }
        let (y, baseline) = match valign {
          "Middle" => (top + rh / 2.0, "central")
          "Bottom" => (top + rh, "text-after-edge")
          _ => (top, "hanging")
        }
        let clip_attr = if clip && rw > 0.0 && rh > 0.0 {
          let cid = "p\{page.number}c\{clip_id}"
          clip_id = clip_id + 1
          let cx = fmt_num(left)
          let cy = fmt_num(top)
          let cw = fmt_num(rw)
          let ch = fmt_num(rh)
          defs.write_string(
            "    <clipPath id=\"\{cid}\"><rect x=\"\{cx}\" y=\"\{cy}\" width=\"\{cw}\" height=\"\{ch}\"/></clipPath>\n",
          )
          " clip-path=\"url(#\{cid})\""
        } else {
          ""
        }
        let sx = fmt_num(x)
        let sy = fmt_num(y)
        let fs = fmt_num(font.size_pt)
        let fam = xml_escape(font.family)
        let fc = color_hex(color)
        let style_attr = if font.italic { " font-style=\"italic\"" } else { "" }
        let deco_attr = if font.underline {
          " text-decoration=\"underline\""
        } else {
          ""
        }
        let escaped = xml_escape(text)
        body.write_string(
          "  <text x=\"\{sx}\" y=\"\{sy}\" font-family=\"\{fam}, sans-serif\" font-size=\"\{fs}\" font-weight=\"\{font.weight}\"\{style_attr}\{deco_attr} fill=\"\{fc}\" text-anchor=\"\{anchor}\" dominant-baseline=\"\{baseline}\"\{clip_attr}>\{escaped}</text>\n",
        )
      }
      Image(asset~, ..) =>
        raise @common.NotImplemented(feature="render.svg.image(\{asset})")
    }
  }
  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{w} \{h}\" width=\"\{w}pt\" height=\"\{h}pt\" data-page=\"\{page.number}\">\n",
  )
  let defs_s = defs.to_string()
  if defs_s.length() > 0 {
    sb.write_string("  <defs>\n")
    sb.write_string(defs_s)
    sb.write_string("  </defs>\n")
  }
  sb.write_string(
    "  <rect x=\"0\" y=\"0\" width=\"\{w}\" height=\"\{h}\" fill=\"#ffffff\"/>\n",
  )
  sb.write_string(body.to_string())
  sb.write_string("</svg>\n")
  sb.to_string()
}
