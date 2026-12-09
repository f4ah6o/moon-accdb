///|
/// Convert millimetres to points (1 inch = 25.4 mm = 72 pt).
fn mm_to_pt(mm : Double) -> Double {
  mm * 72.0 / 25.4
}

///|
fn pt_val(p : @common.Pt) -> Double {
  let @common.Pt(v) = p
  v
}

///|
fn default_font() -> @common.FontSpec {
  {
    family: "MS Pゴシック",
    size_pt: 10.0,
    weight: 400,
    italic: false,
    underline: false,
  }
}

///|
fn black() -> @common.Color {
  { r: 0, g: 0, b: 0, }
}

///|
/// Band/page layout of a report into a display list (MVP 1: ReportHeader, PageHeader,
/// Detail, PageFooter, ReportFooter, 2-pass pagination for `[Pages]`).
/// Groups and VBA UDF expressions are explicitly refused until MVP 2.
pub fn layout(
  report : @report.ReportIr,
  ds : &@datasource.DataSource,
) -> @display.DisplayList raise @common.IrError {
  layout_with_context(report, Map::new(), ds)
}

///|
/// Full MVP 1 report layout entry point with access to compiled queries, optional
/// schema metadata (used to recognize SQLite `INTEGER` columns that hold ×10^4
/// `Currency` values), and runtime query parameter bindings.
pub fn layout_with_context(
  report : @report.ReportIr,
  queries : Map[String, @query.QueryIr],
  ds : &@datasource.DataSource,
  schema? : @schema.SchemaIr,
  params~ : Map[String, @datasource.Value] = Map::new(),
) -> @display.DisplayList raise @common.IrError {
  if report.groups.length() > 0 {
    raise @common.NotImplemented(feature="layout.groups")
  }
  let (sql, bound_values) = resolve_record_source(report, queries, params)
  let rs = ds.query(sql, bound_values) catch {
    @datasource.Sql(code~, message~) =>
      raise @common.Invalid(
        "layout(\{report.name}): query failed [\{code}]: \{message}",
      )
    @datasource.Unsupported(msg) =>
      raise @common.NotSupported(feature="datasource(\{msg})", at=None)
  }
  let currency_cols = collect_currency_columns(schema)
  let rows = build_row_maps(rs, currency_cols)
  layout_rows(report, rows)
}

///|
fn resolve_record_source(
  report : @report.ReportIr,
  queries : Map[String, @query.QueryIr],
  params : Map[String, @datasource.Value],
) -> (String, Array[@datasource.Value]) raise @common.IrError {
  let src = report.record_source.trim().to_string()
  if src.length() == 0 {
    raise @common.Invalid("layout(\{report.name}): empty record_source")
  }
  match queries.get(src) {
    Some(q) =>
      match q.status {
        Compiled => {
          let sqlite_sql = match q.sqlite_sql {
            Some(s) => s
            None =>
              raise @common.Invalid(
                "layout(\{report.name}): compiled query \{q.name} missing sqlite_sql",
              )
          }
          bind_named_params(sqlite_sql, q.params, params)
        }
        Pending =>
          if q.kind == Crosstab {
            raise @common.NotImplemented(feature="runtime.crosstab(\{q.name})")
          } else {
            raise @common.NotImplemented(feature="runtime.query(\{q.name})")
          }
        Unsupported(features~) => {
          let joined = features.join(", ")
          raise @common.NotSupported(
            feature="query(\{q.name}): \{joined}",
            at=None,
          )
        }
      }
    None =>
      // Direct table record source
      ("SELECT * FROM \"\{escape_ident(src)}\"", [])
  }
}

///|
/// Replace `:param_N` placeholders in `sql` with positional `?` in order of occurrence,
/// producing the matching `Array[Value]` for `DataSource::query`.
fn bind_named_params(
  sql : String,
  declared : Array[@query.QueryParam],
  supplied : Map[String, @datasource.Value],
) -> (String, Array[@datasource.Value]) raise @common.IrError {
  if declared.length() == 0 {
    return (sql, [])
  }
  let param_map : Map[String, @datasource.Value] = Map::new()
  for p in declared {
    match supplied.get(p.name) {
      Some(v) => param_map[p.placeholder] = v
      None =>
        raise @common.Invalid(
          "missing required query parameter \{p.name} (\{p.placeholder})",
        )
    }
  }
  let chars = sql.to_array()
  let n = chars.length()
  let sb = StringBuilder()
  let bound : Array[@datasource.Value] = []
  let mut i = 0
  let mut in_single = false
  let mut in_double = false
  while i < n {
    let c = chars[i]
    if in_single {
      sb.write_char(c)
      if c == '\'' {
        if i + 1 < n && chars[i + 1] == '\'' {
          sb.write_char('\'')
          i = i + 2
          continue
        }
        in_single = false
      }
      i = i + 1
      continue
    }
    if in_double {
      sb.write_char(c)
      if c == '"' {
        if i + 1 < n && chars[i + 1] == '"' {
          sb.write_char('"')
          i = i + 2
          continue
        }
        in_double = false
      }
      i = i + 1
      continue
    }
    if c == '\'' {
      in_single = true
      sb.write_char(c)
      i = i + 1
      continue
    }
    if c == '"' {
      in_double = true
      sb.write_char(c)
      i = i + 1
      continue
    }
    if c == ':' && i + 1 < n && is_param_char(chars[i + 1]) {
      let start = i
      i = i + 1
      while i < n && is_param_char(chars[i]) {
        i = i + 1
      }
      let ph = sql[start:i].to_string()
      match param_map.get(ph) {
        Some(v) => {
          sb.write_char('?')
          bound.push(v)
        }
        None => sb.write_string(ph)
      }
      continue
    }
    sb.write_char(c)
    i = i + 1
  }
  (sb.to_string(), bound)
}

///|
fn is_param_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_'
}

///|
fn escape_ident(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if c == '"' {
      sb.write_string("\"\"")
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn collect_currency_columns(schema : @schema.SchemaIr?) -> Map[String, Bool] {
  let cols : Map[String, Bool] = Map::new()
  match schema {
    None => cols
    Some(s) => {
      for t in s.tables {
        for c in t.columns {
          if c.access_type == Currency {
            cols[c.name] = true
            cols[ascii_upper(c.name)] = true
          }
        }
      }
      cols
    }
  }
}

///|
fn build_row_maps(
  rs : @datasource.ResultSet,
  currency_cols : Map[String, Bool],
) -> Array[Map[String, @datasource.Value]] {
  let out : Array[Map[String, @datasource.Value]] = []
  for row in rs.rows {
    let m : Map[String, @datasource.Value] = Map::new()
    for i = 0; i < rs.columns.length() && i < row.length(); i = i + 1 {
      let col_name = rs.columns[i].name
      let raw_val = row[i]
      let val : @datasource.Value = match raw_val {
        Int(n) if currency_cols.contains(col_name) ||
          currency_cols.contains(ascii_upper(col_name)) => Currency(n)
        other => other
      }
      m[col_name] = val
      m[ascii_upper(col_name)] = val
    }
    out.push(m)
  }
  out
}

///|
/// A placed band recorded during pass 1; pass 2 renders it once `total_pages` is known
/// so `[Page]` and `[Pages]` resolve without sentinel hacks.
priv struct PlacedBand {
  section : @report.SectionIr
  y_pt : Double
  row : Map[String, @datasource.Value]
}

///|
fn layout_rows(
  report : @report.ReportIr,
  rows : Array[Map[String, @datasource.Value]],
) -> @display.DisplayList raise @common.IrError {
  let page_w = mm_to_pt(report.page_mm.width_mm)
  let page_h = mm_to_pt(report.page_mm.height_mm)
  let m_left = mm_to_pt(report.page_mm.margin_left_mm)
  let m_top = mm_to_pt(report.page_mm.margin_top_mm)
  let m_bottom = mm_to_pt(report.page_mm.margin_bottom_mm)
  let content_bottom = page_h - m_bottom

  let report_header = find_section(report.sections, ReportHeader)
  let page_header = find_section(report.sections, PageHeader)
  let detail = find_section(report.sections, Detail)
  let page_footer = find_section(report.sections, PageFooter)
  let report_footer = find_section(report.sections, ReportFooter)

  let pf_h = match page_footer {
    Some(s) if s.visible => pt_val(s.height)
    _ => 0.0
  }
  let body_limit = content_bottom - pf_h
  let empty_row : Map[String, @datasource.Value] = Map::new()

  // Pass 1: paginate bands onto pages
  let page_bands : Array[Array[PlacedBand]] = []
  let mut cur_bands : Array[PlacedBand] = []
  let mut y = m_top

  let start_page = fn(first : Bool) -> Unit {
    cur_bands = []
    y = m_top
    if first {
      match report_header {
        Some(rh) if rh.visible => {
          cur_bands.push({ section: rh, y_pt: y, row: empty_row, })
          y = y + pt_val(rh.height)
        }
        _ => ()
      }
    }
    match page_header {
      Some(ph) if ph.visible => {
        cur_bands.push({ section: ph, y_pt: y, row: empty_row, })
        y = y + pt_val(ph.height)
      }
      _ => ()
    }
  }

  let finish_page = fn() -> Unit {
    match page_footer {
      Some(pf) if pf.visible =>
        cur_bands.push({
          section: pf,
          y_pt: content_bottom - pf_h,
          row: empty_row,
        })
      _ => ()
    }
    page_bands.push(cur_bands)
  }

  start_page(true)
  match detail {
    Some(det) if det.visible => {
      let det_h = pt_val(det.height)
      for row in rows {
        if y + det_h > body_limit + 0.001 && cur_bands.length() > 0 {
          finish_page()
          start_page(false)
        }
        cur_bands.push({ section: det, y_pt: y, row, })
        y = y + det_h
      }
    }
    _ => ()
  }
  match report_footer {
    Some(rf) if rf.visible => {
      let rf_h = pt_val(rf.height)
      if y + rf_h > body_limit + 0.001 {
        finish_page()
        start_page(false)
      }
      cur_bands.push({ section: rf, y_pt: y, row: empty_row, })
      y = y + rf_h
    }
    _ => ()
  }
  finish_page()

  // Group controls by section name for O(1) lookup
  let controls_by_sec : Map[String, Array[@report.ControlIr]] = Map::new()
  for c in report.controls {
    match controls_by_sec.get(c.section) {
      Some(arr) => arr.push(c)
      None => controls_by_sec[c.section] = [c]
    }
  }

  // Pass 2: emit DrawCommands with final (page, total_pages)
  let total_pages = page_bands.length()
  let pages : Array[@display.DisplayPage] = []
  let font_set : Map[String, Bool] = Map::new()
  for p_idx = 0; p_idx < total_pages; p_idx = p_idx + 1 {
    let page_num = p_idx + 1
    let cmds : Array[@display.DrawCommand] = []
    for band in page_bands[p_idx] {
      match band.section.back_color {
        Some(bg) =>
          cmds.push(
            Rect(
              rect={
                left: @common.Pt(m_left),
                top: @common.Pt(band.y_pt),
                width: report.page_mm.body_width,
                height: band.section.height,
              },
              fill=Some(bg),
              stroke=None,
              stroke_width=@common.Pt(0.0),
            ),
          )
        None => ()
      }
      let env : EvalEnv = { row: band.row, page: page_num, pages: total_pages, }
      match controls_by_sec.get(band.section.name) {
        Some(ctls) =>
          for ctl in ctls {
            if !ctl.visible {
              continue
            }
            emit_control(ctl, m_left, band.y_pt, env, cmds, font_set)
          }
        None => ()
      }
    }
    pages.push({
      number: page_num,
      width: @common.Pt(page_w),
      height: @common.Pt(page_h),
      commands: cmds,
    })
  }
  let fonts : Array[String] = []
  for f, _ in font_set {
    fonts.push(f)
  }
  fonts.sort_by(fn(a, b) { a.lexical_compare(b) })
  { ir_version: @common.IR_VERSION, report: report.name, pages, fonts, }
}

///|
fn find_section(
  sections : Array[@report.SectionIr],
  kind : @report.SectionKind,
) -> @report.SectionIr? {
  for s in sections {
    if s.kind == kind {
      return Some(s)
    }
  }
  None
}

///|
fn emit_control(
  ctl : @report.ControlIr,
  origin_x : Double,
  origin_y : Double,
  env : EvalEnv,
  cmds : Array[@display.DrawCommand],
  font_set : Map[String, Bool],
) -> Unit raise @common.IrError {
  let abs_rect : @common.Rect = {
    left: @common.Pt(origin_x + pt_val(ctl.rect.left)),
    top: @common.Pt(origin_y + pt_val(ctl.rect.top)),
    width: ctl.rect.width,
    height: ctl.rect.height,
  }
  match ctl.control_type {
    Line => {
      let (w, col, dash) = match ctl.border {
        Some(b) => (b.width, b.color.unwrap_or(black()), dash_of_style(b.style))
        None => (@common.Pt(0.5), black(), [])
      }
      let x1 = pt_val(abs_rect.left)
      let y1 = pt_val(abs_rect.top)
      let x2 = x1 + pt_val(abs_rect.width)
      let y2 = y1 + pt_val(abs_rect.height)
      cmds.push(
        Line(
          x1=@common.Pt(x1),
          y1=@common.Pt(y1),
          x2=@common.Pt(x2),
          y2=@common.Pt(y2),
          width=w,
          color=col,
          dash~,
        ),
      )
    }
    Rectangle => {
      let (stroke, sw) = match ctl.border {
        Some(b) if b.style != "Transparent" =>
          (Some(b.color.unwrap_or(black())), b.width)
        _ => (Some(black()), @common.Pt(0.5))
      }
      cmds.push(
        Rect(rect=abs_rect, fill=ctl.back_color, stroke~, stroke_width=sw),
      )
    }
    Label => {
      emit_control_box(ctl, abs_rect, cmds)
      let text = ctl.caption.unwrap_or("")
      let font = ctl.font.unwrap_or(default_font())
      font_set[font.family] = true
      cmds.push(
        Text(
          rect=abs_rect,
          text~,
          font~,
          color=ctl.fore_color.unwrap_or(black()),
          align=normalize_align(ctl.text_align),
          valign="Top",
          clip=true,
        ),
      )
    }
    TextBox => {
      emit_control_box(ctl, abs_rect, cmds)
      let text = match ctl.control_source {
        Some(cs) => {
          let val = eval_control_source(cs.raw, env)
          format_value(val, ctl.format)
        }
        None => ""
      }
      let font = ctl.font.unwrap_or(default_font())
      font_set[font.family] = true
      cmds.push(
        Text(
          rect=abs_rect,
          text~,
          font~,
          color=ctl.fore_color.unwrap_or(black()),
          align=normalize_align(ctl.text_align),
          valign="Top",
          clip=true,
        ),
      )
    }
    PageBreak => ()
    _ => raise @common.NotImplemented(feature="layout.control(\{ctl.name})")
  }
}

///|
fn emit_control_box(
  ctl : @report.ControlIr,
  rect : @common.Rect,
  cmds : Array[@display.DrawCommand],
) -> Unit {
  let stroke : (@common.Color?, @common.Pt) = match ctl.border {
    Some(b) if b.style != "Transparent" =>
      (Some(b.color.unwrap_or(black())), b.width)
    _ => (None, @common.Pt(0.0))
  }
  if ctl.back_color is Some(_) || stroke.0 is Some(_) {
    cmds.push(
      Rect(rect~, fill=ctl.back_color, stroke=stroke.0, stroke_width=stroke.1),
    )
  }
}

///|
fn normalize_align(a : String?) -> String {
  match a {
    Some("Right") => "Right"
    Some("Center") => "Center"
    _ => "Left"
  }
}

///|
fn dash_of_style(style : String) -> Array[Double] {
  match style {
    "Dash" => [4.0, 2.0]
    "ShortDash" => [2.0, 2.0]
    "Dot" => [1.0, 2.0]
    "DashDot" => [4.0, 2.0, 1.0, 2.0]
    _ => []
  }
}
