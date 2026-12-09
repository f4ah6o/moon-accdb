///|
fn pt_val(p : @common.Pt) -> Double {
  let @common.Pt(v) = p
  v
}

///|
fn color_json(c : @common.Color) -> Json {
  let m : Map[String, Json] = Map([])
  m["r"] = Json::number(c.r.to_double())
  m["g"] = Json::number(c.g.to_double())
  m["b"] = Json::number(c.b.to_double())
  m["a"] = Json::number(255.0)
  Json::object(m)
}

///|
/// CJK-aware advance estimate (ASCII ~0.6em, non-ASCII ~1.0em) so `bdf.mbt`'s
/// `encodeDiagramDocument` computes tight page/object bounding boxes for Japanese text.
fn estimate_advance(text : String, font_size : Double) -> Double {
  let mut units = 0.0
  for c in text {
    if c.to_int() >= 0x80 {
      units = units + 1.0
    } else {
      units = units + 0.6
    }
  }
  units * font_size
}

///|
fn clamp_weight(w : Int32) -> Int32 {
  if w < 100 {
    100
  } else if w > 900 {
    900
  } else {
    w
  }
}

///|
/// Convert a `DisplayList` into the multi-page JSON document expected by
/// `bdf.mbt/plugin/diagram-bdf` (`encodeDiagramDocument`), which `bdf.mbt/pdf`
/// (`exportPdf`) then writes to PDF with TrueType/OpenType font subsetting (ADR-0004).
pub fn to_bdf_diagram_json(
  list : @display.DisplayList,
) -> Json raise @common.IrError {
  if list.pages.length() == 0 {
    raise @common.Invalid("render.pdf_bdf: display list has no pages")
  }
  let pages_json : Array[Json] = []
  for page in list.pages {
    let prims : Array[Json] = []
    for cmd in page.commands {
      match cmd {
        Rect(rect~, fill~, stroke~, stroke_width~) => {
          let obj : Map[String, Json] = Map([])
          obj["kind"] = Json::string("rect")
          obj["x"] = Json::number(pt_val(rect.left))
          obj["y"] = Json::number(pt_val(rect.top))
          obj["w"] = Json::number(pt_val(rect.width))
          obj["h"] = Json::number(pt_val(rect.height))
          match fill {
            Some(c) => obj["fill"] = color_json(c)
            None => ()
          }
          match stroke {
            Some(c) => {
              obj["stroke"] = color_json(c)
              obj["strokeWidth"] = Json::number(pt_val(stroke_width))
            }
            None => ()
          }
          prims.push(Json::object(obj))
        }
        Line(x1~, y1~, x2~, y2~, width~, color~, dash~) => {
          let obj : Map[String, Json] = Map([])
          obj["kind"] = Json::string("polyline")
          obj["points"] = Json::array([
            Json::array([Json::number(pt_val(x1)), Json::number(pt_val(y1))]),
            Json::array([Json::number(pt_val(x2)), Json::number(pt_val(y2))]),
          ])
          obj["stroke"] = color_json(color)
          obj["strokeWidth"] = Json::number(pt_val(width))
          if dash.length() > 0 {
            obj["dash"] = Json::array(dash.map(fn(d) { Json::number(d) }))
          }
          prims.push(Json::object(obj))
        }
        Text(rect~, text~, font~, color~, align~, valign~, ..) => {
          if text.length() == 0 {
            continue
          }
          let left = pt_val(rect.left)
          let top = pt_val(rect.top)
          let rw = pt_val(rect.width)
          let rh = pt_val(rect.height)
          let (x, bdf_align) = match align {
            "Center" => (left + rw / 2.0, "center")
            "Right" => (left + rw, "right")
            _ => (left, "left")
          }
          let (y, baseline) = match valign {
            "Middle" => (top + rh / 2.0, "middle")
            "Bottom" => (top + rh, "bottom")
            _ => (top, "top")
          }
          let obj : Map[String, Json] = Map([])
          obj["kind"] = Json::string("text")
          obj["x"] = Json::number(x)
          obj["y"] = Json::number(y)
          obj["text"] = Json::string(text)
          obj["fontSize"] = Json::number(font.size_pt)
          obj["advance"] = Json::number(estimate_advance(text, font.size_pt))
          obj["family"] = Json::string(font.family)
          obj["weight"] = Json::number(clamp_weight(font.weight).to_double())
          obj["style"] = Json::string(
            if font.italic {
              "italic"
            } else {
              "normal"
            },
          )
          obj["align"] = Json::string(bdf_align)
          obj["baseline"] = Json::string(baseline)
          obj["fill"] = color_json(color)
          prims.push(Json::object(obj))
        }
        Image(asset~, ..) =>
          raise @common.NotImplemented(feature="render.pdf_bdf.image(\{asset})")
      }
    }
    let page_obj : Map[String, Json] = Map::new()
    page_obj["width"] = Json::number(pt_val(page.width))
    page_obj["height"] = Json::number(pt_val(page.height))
    page_obj["primitives"] = Json::array(prims)
    pages_json.push(Json::object(page_obj))
  }
  let root : Map[String, Json] = Map::new()
  root["source"] = Json::string("moon-accdb")
  root["title"] = Json::string(list.report)
  root["pages"] = Json::array(pages_json)
  Json::object(root)
}

///|
/// Retained from Phase 0: pure-MoonBit PDF byte emission is not wired directly; use
/// `to_bdf_diagram_json` + `bdf.mbt` (`encodeDiagramDocument` -> `exportPdf`) in JS/Node.
pub fn to_pdf(_list : @display.DisplayList) -> Bytes raise @common.IrError {
  raise @common.NotImplemented(feature="render.pdf_bdf")
}
