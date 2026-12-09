///|
/// Parse an Access SaveAsText document (`Version =21`, nested `Begin ... End`,
/// `Key = Value`, binary `Key = Begin ... End`, and `CodeBehindForm`).
pub fn parse_document(
  text : String,
  file~ : String,
) -> SatDocument raise @common.IrError {
  let raw_lines = split_lines(text)
  let lines : Array[(Int32, String)] = []
  for i = 0; i < raw_lines.length(); i = i + 1 {
    lines.push((i + 1, raw_lines[i]))
  }
  let top_props : Array[(String, SatValue)] = []
  let blocks : Array[SatBlock] = []
  let mut idx = 0
  let mut has_code_behind = false
  let mut code_behind_source : String? = None
  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = raw_line.trim().to_string()
    if trimmed.length() == 0 {
      idx = idx + 1
      continue
    }
    if trimmed == "CodeBehindForm" {
      has_code_behind = true
      code_behind_source = Some(join_remaining(lines, idx + 1))
      break
    }
    if is_begin_line(trimmed) {
      let (block, next_idx, cb, cb_src) = parse_block(lines, idx, file)
      blocks.push(block)
      idx = next_idx
      if cb {
        has_code_behind = true
        code_behind_source = cb_src
        break
      }
      continue
    }
    match split_key_value(trimmed) {
      Some((k, v_raw)) => {
        let (val, next_idx) = parse_value(v_raw, lines, idx + 1, file, line_no)
        top_props.push((k, val))
        idx = next_idx
      }
      None =>
        raise @common.Invalid(
          "\{file}:\{line_no}: unexpected line in SaveAsText: \{trimmed}",
        )
    }
  }
  { props: top_props, blocks, has_code_behind, code_behind_source, }
}

///|
fn parse_block(
  lines : Array[(Int32, String)],
  start_idx : Int32,
  file : String,
) -> (SatBlock, Int32, Bool, String?) raise @common.IrError {
  let (start_line, raw_start) = lines[start_idx]
  let trimmed_start = raw_start.trim().to_string()
  let col = leading_spaces(raw_start) + 1
  let tag : String? = if trimmed_start == "Begin" {
    None
  } else {
    let rest = trimmed_start[6:].to_string().trim().to_string()
    if rest.length() == 0 {
      None
    } else {
      Some(rest)
    }
  }
  let props : Array[(String, SatValue)] = []
  let children : Array[SatBlock] = []
  let mut idx = start_idx + 1
  let mut has_cb = false
  let mut cb_src : String? = None
  while idx < lines.length() {
    let (line_no, raw_line) = lines[idx]
    let trimmed = raw_line.trim().to_string()
    if trimmed.length() == 0 {
      idx = idx + 1
      continue
    }
    if trimmed == "End" {
      return (
        { tag, props, children, source: { file, line: start_line, col, }, },
        idx + 1,
        has_cb,
        cb_src,
      )
    }
    if trimmed == "CodeBehindForm" {
      has_cb = true
      // In synthetic dumps `CodeBehindForm` may appear immediately before closing `End`;
      // in real Access dumps it appears after `Begin Report ... End` followed by VBA lines.
      // Peek next non-empty line: if it is `End`, consume up to `End`; otherwise treat rest as VBA.
      if idx + 1 < lines.length() &&
        lines[idx + 1].1.trim().to_string() == "End" {
        idx = idx + 1
        continue
      }
      cb_src = Some(join_remaining(lines, idx + 1))
      return (
        { tag, props, children, source: { file, line: start_line, col, }, },
        lines.length(),
        true,
        cb_src,
      )
    }
    if is_begin_line(trimmed) {
      let (child, next_idx, child_cb, child_src) = parse_block(lines, idx, file)
      children.push(child)
      idx = next_idx
      if child_cb {
        has_cb = true
        cb_src = child_src
      }
      continue
    }
    match split_key_value(trimmed) {
      Some((k, v_raw)) => {
        let (val, next_idx) = parse_value(v_raw, lines, idx + 1, file, line_no)
        props.push((k, val))
        idx = next_idx
      }
      None =>
        raise @common.Invalid(
          "\{file}:\{line_no}: unexpected line inside Begin block: \{trimmed}",
        )
    }
  }
  raise @common.Invalid("\{file}:\{start_line}: unterminated Begin block")
}

///|
fn parse_value(
  v_raw : String,
  lines : Array[(Int32, String)],
  next_idx : Int32,
  file : String,
  line_no : Int32,
) -> (SatValue, Int32) raise @common.IrError {
  let trimmed = v_raw.trim().to_string()
  if trimmed == "Begin" {
    // Hex binary block (e.g., PrtMip = Begin ... End)
    let buf : Array[Byte] = []
    let mut idx = next_idx
    while idx < lines.length() {
      let t = lines[idx].1.trim().to_string()
      if t == "End" {
        return (Binary(Bytes::from_array(buf)), idx + 1)
      }
      parse_hex_line(t, buf, file, lines[idx].0)
      idx = idx + 1
    }
    raise @common.Invalid("\{file}:\{line_no}: unterminated binary Begin block")
  }
  if trimmed.has_prefix("\"") {
    let sb = StringBuilder()
    let mut idx = next_idx
    let first = unquote_sat_string(trimmed, file, line_no)
    sb.write_string(first)
    // SaveAsText wraps long strings across continuation lines that start with `"`
    while idx < lines.length() {
      let t = lines[idx].1.trim().to_string()
      if t.has_prefix("\"") {
        sb.write_string(unquote_sat_string(t, file, lines[idx].0))
        idx = idx + 1
      } else {
        break
      }
    }
    return (Str(sb.to_string()), idx)
  }
  if is_numeric_literal(trimmed) {
    return (Num(trimmed), next_idx)
  }
  (Ident(trimmed), next_idx)
}

///|
fn parse_hex_line(
  line : String,
  out : Array[Byte],
  file : String,
  line_no : Int32,
) -> Unit raise @common.IrError {
  // Access hex blocks look like `0x00000000 0x...` or raw hex pairs `00 01 ...` or `0x0500...`
  let s = line.trim().to_string()
  if s.length() == 0 {
    return
  }
  let hex_chars : Array[Char] = []
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == ' ' || c == '\t' {
      i = i + 1
      continue
    }
    if c == '0' &&
      i + 1 < chars.length() &&
      (chars[i + 1] == 'x' || chars[i + 1] == 'X') {
      i = i + 2
      continue
    }
    hex_chars.push(c)
    i = i + 1
  }
  if hex_chars.length() % 2 != 0 {
    raise @common.Invalid(
      "\{file}:\{line_no}: odd hex digit count in binary block",
    )
  }
  let mut j = 0
  while j < hex_chars.length() {
    let hi = hex_nibble(hex_chars[j], file, line_no)
    let lo = hex_nibble(hex_chars[j + 1], file, line_no)
    out.push(((hi << 4) | lo).to_byte())
    j = j + 2
  }
}

///|
fn hex_nibble(
  c : Char,
  file : String,
  line_no : Int32,
) -> Int32 raise @common.IrError {
  let n = c.to_int()
  if n >= 48 && n <= 57 {
    n - 48
  } else if n >= 65 && n <= 70 {
    n - 55
  } else if n >= 97 && n <= 102 {
    n - 87
  } else {
    raise @common.Invalid("\{file}:\{line_no}: invalid hex digit '\{c}'")
  }
}

///|
fn unquote_sat_string(
  s : String,
  file : String,
  line_no : Int32,
) -> String raise @common.IrError {
  let chars = s.to_array()
  if chars.length() < 2 || chars[0] != '"' || chars[chars.length() - 1] != '"' {
    raise @common.Invalid("\{file}:\{line_no}: malformed quoted string: \{s}")
  }
  let sb = StringBuilder()
  let mut i = 1
  let end = chars.length() - 1
  while i < end {
    let c = chars[i]
    if c == '"' && i + 1 < end && chars[i + 1] == '"' {
      sb.write_char('"')
      i = i + 2
    } else if c == '\\' && i + 1 < end && chars[i + 1] == 'r' {
      sb.write_char('\r')
      i = i + 2
    } else if c == '\\' && i + 1 < end && chars[i + 1] == 'n' {
      sb.write_char('\n')
      i = i + 2
    } else {
      sb.write_char(c)
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn is_begin_line(trimmed : String) -> Bool {
  trimmed == "Begin" || trimmed.has_prefix("Begin ")
}

///|
fn split_key_value(trimmed : String) -> (String, String)? {
  let chars = trimmed.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '=' {
      let key = trimmed[:i].to_string().trim().to_string()
      let val = trimmed[i + 1:].to_string().trim().to_string()
      if key.length() > 0 {
        return Some((key, val))
      }
      return None
    }
  }
  None
}

///|
fn is_numeric_literal(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  let chars = s.to_array()
  let mut i = 0
  if chars[0] == '-' || chars[0] == '+' {
    i = 1
  }
  if i >= chars.length() {
    return false
  }
  let mut has_digit = false
  let mut has_dot = false
  while i < chars.length() {
    let c = chars[i]
    if c >= '0' && c <= '9' {
      has_digit = true
    } else if c == '.' && !has_dot {
      has_dot = true
    } else {
      return false
    }
    i = i + 1
  }
  has_digit
}

///|
fn leading_spaces(s : String) -> Int32 {
  let mut count = 0
  for c in s {
    if c == ' ' || c == '\t' {
      count = count + 1
    } else {
      break
    }
  }
  count
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let chars = text.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '\r' {
      if i + 1 < chars.length() && chars[i + 1] == '\n' {
        i = i + 1
      }
      out.push(sb.to_string())
      sb.reset()
    } else if c == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(c)
    }
    i = i + 1
  }
  let tail = sb.to_string()
  if tail.length() > 0 || out.length() == 0 {
    out.push(tail)
  }
  out
}

///|
fn join_remaining(lines : Array[(Int32, String)], start : Int32) -> String {
  let out : Array[String] = []
  for i = start; i < lines.length(); i = i + 1 {
    out.push(lines[i].1)
  }
  out.join("\n")
}

///|
/// Extract report name from a path like `reports/R_受注明細書.txt` -> `R_受注明細書`.
fn stem_from_path(file : String) -> String {
  let chars = file.to_array()
  let mut last_sep = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' || chars[i] == '\\' {
      last_sep = i
    }
  }
  let base = file[last_sep + 1:].to_string()
  let bchars = base.to_array()
  let mut last_dot = -1
  for i = 0; i < bchars.length(); i = i + 1 {
    if bchars[i] == '.' {
      last_dot = i
    }
  }
  if last_dot > 0 {
    base[:last_dot].to_string()
  } else {
    base
  }
}

///|
/// Parse a SaveAsText `Begin ... End` document into a normalized `ReportIr`.
pub fn parse_report(
  text : String,
  file~ : String,
) -> @report.ReportIr raise @common.IrError {
  let doc = parse_document(text, file~)
  let mut report_block : SatBlock? = None
  for b in doc.blocks {
    if b.tag == Some("Report") {
      report_block = Some(b)
      break
    }
  }
  let rb = match report_block {
    Some(b) => b
    None => raise @common.Invalid("\{file}: missing `Begin Report` block")
  }
  let name = stem_from_path(file)
  let module_name = "Report_\{name}"
  let mut record_source = ""
  let mut body_width = @common.Pt::from_twips(0)
  let mut prt_mip : Bytes? = None
  let mut width_mm = 210.0
  let mut height_mm = 297.0
  let mut orientation = "Portrait"
  let mut margin_top_mm = 10.0
  let mut margin_right_mm = 10.0
  let mut margin_bottom_mm = 10.0
  let mut margin_left_mm = 10.0
  let extra : Map[String, String] = {}
  for kv in rb.props {
    let (k, v) = kv
    match k {
      "RecordSource" => record_source = sat_value_string(v)
      "Width" => body_width = @common.Pt::from_twips(sat_value_int(v, file, k))
      "PrtMip" =>
        match v {
          Binary(bs) => prt_mip = Some(bs)
          _ => extra[k] = sat_value_string(v)
        }
      // Synthetic/optional page overrides for fixtures without binary PrtDevMode
      "PageWidthMm" => width_mm = sat_value_double(v, file, k)
      "PageHeightMm" => height_mm = sat_value_double(v, file, k)
      "PageOrientation" => orientation = sat_value_string(v)
      _ => extra[k] = sat_value_string(v)
    }
  }
  // Microsoft Learn `Report.PrtMip`: 28-byte structure whose first four 32-bit LE
  // signed ints are LeftMargin, TopMargin, RightMargin, BottomMargin in twips.
  match prt_mip {
    Some(bs) if bs.length() >= 16 => {
      margin_left_mm = @common.Pt::from_twips(read_i32_le(bs, 0)).to_mm()
      margin_top_mm = @common.Pt::from_twips(read_i32_le(bs, 4)).to_mm()
      margin_right_mm = @common.Pt::from_twips(read_i32_le(bs, 8)).to_mm()
      margin_bottom_mm = @common.Pt::from_twips(read_i32_le(bs, 12)).to_mm()
    }
    _ => ()
  }
  let page_mm : @report.PageSpec = {
    width_mm,
    height_mm,
    orientation,
    margin_top_mm,
    margin_right_mm,
    margin_bottom_mm,
    margin_left_mm,
    body_width,
  }
  let sections : Array[@report.SectionIr] = []
  let controls : Array[@report.ControlIr] = []
  let groups : Array[@report.GroupIr] = []
  collect_report_children(
    rb.children,
    module_name,
    file,
    sections,
    controls,
    groups,
  )
  let code_behind : String? = if doc.has_code_behind {
    Some(module_name)
  } else {
    None
  }
  {
    ir_version: @common.IR_VERSION,
    name,
    page_mm,
    record_source,
    groups,
    sections,
    controls,
    code_behind,
    source: rb.source,
    extra,
  }
}

///|
fn collect_report_children(
  children : Array[SatBlock],
  module_name : String,
  file : String,
  sections : Array[@report.SectionIr],
  controls : Array[@report.ControlIr],
  groups : Array[@report.GroupIr],
) -> Unit raise @common.IrError {
  for child in children {
    match child.tag {
      None =>
        // Anonymous `Begin ... End` wrapper: flatten into parent.
        collect_report_children(
          child.children,
          module_name,
          file,
          sections,
          controls,
          groups,
        )
      Some("GroupLevel") => groups.push(normalize_group(child, file))
      Some(tag) =>
        match section_kind_of(tag) {
          Some(kind) => {
            let sec = normalize_section(child, kind, module_name, file)
            sections.push(sec)
            collect_section_controls(
              child.children,
              sec.name,
              module_name,
              file,
              controls,
            )
          }
          None =>
            // Default control templates in the report header wrapper (e.g. Begin Label)
            // sit outside any section; skip template defaults that carry no coordinates.
            ()
        }
    }
  }
}

///|
fn section_kind_of(tag : String) -> @report.SectionKind? {
  match tag {
    "ReportHeader" => Some(ReportHeader)
    "PageHeader" => Some(PageHeader)
    "Section" => Some(Detail)
    "PageFooter" => Some(PageFooter)
    "ReportFooter" => Some(ReportFooter)
    "GroupHeader" => Some(GroupHeader(level=0))
    "GroupFooter" => Some(GroupFooter(level=0))
    _ =>
      if tag.has_prefix("GroupHeader") {
        let lvl = parse_trailing_int(tag, 11)
        Some(GroupHeader(level=lvl))
      } else if tag.has_prefix("GroupFooter") {
        let lvl = parse_trailing_int(tag, 11)
        Some(GroupFooter(level=lvl))
      } else {
        None
      }
  }
}

///|
fn parse_trailing_int(s : String, start : Int32) -> Int32 {
  let rest = s[start:].to_string()
  @string.parse_int(rest) catch {
    _ => 0
  }
}

///|
fn normalize_group(
  b : SatBlock,
  file : String,
) -> @report.GroupIr raise @common.IrError {
  let mut expr = @expr.ExprText::raw_only("")
  let mut descending = false
  let mut group_on = "EachValue"
  let mut interval = 1
  let mut has_header = false
  let mut has_footer = false
  let mut keep_together = "No"
  for kv in b.props {
    let (k, v) = kv
    match k {
      "ControlSource" => expr = @expr.ExprText::raw_only(sat_value_string(v))
      "SortOrder" => descending = sat_value_bool_default_false(v)
      "GroupOn" => group_on = sat_value_string(v)
      "GroupInterval" => interval = sat_value_int(v, file, k)
      "GroupHeader" => has_header = sat_value_bool_default_false(v)
      "GroupFooter" => has_footer = sat_value_bool_default_false(v)
      "KeepTogether" => keep_together = sat_value_string(v)
      _ => ()
    }
  }
  {
    expr,
    descending,
    group_on,
    interval,
    has_header,
    has_footer,
    keep_together,
  }
}

///|
fn normalize_section(
  b : SatBlock,
  kind : @report.SectionKind,
  module_name : String,
  file : String,
) -> @report.SectionIr raise @common.IrError {
  let mut name = default_section_name(kind)
  let mut height = @common.Pt::from_twips(0)
  let mut can_grow = false
  let mut can_shrink = false
  let mut force_new_page = "None"
  let mut keep_together = false
  let mut visible = true
  let mut back_color : @common.Color? = None
  let raw_events : Array[(String, String)] = []
  let extra : Map[String, String] = {}
  for kv in b.props {
    let (k, v) = kv
    match k {
      "Name" => name = sat_value_string(v)
      "Height" => height = @common.Pt::from_twips(sat_value_int(v, file, k))
      "CanGrow" => can_grow = sat_value_bool_default_false(v)
      "CanShrink" => can_shrink = sat_value_bool_default_false(v)
      "ForceNewPage" => force_new_page = force_new_page_name(v)
      "KeepTogether" => keep_together = sat_value_bool_default_false(v)
      // Access Section.Visible defaults to True, so `Visible = NotDefault` means false.
      "Visible" => visible = sat_value_bool_default_true(v)
      "BackColor" =>
        back_color = Some(
          @common.Color::from_access_long(sat_value_int(v, file, k)),
        )
      "OnFormat" | "OnPrint" | "OnRetreat" =>
        raw_events.push((k, sat_value_string(v)))
      _ => extra[k] = sat_value_string(v)
    }
  }
  let events : Array[@report.EventBinding] = []
  for ev in raw_events {
    events.push(bind_event(ev.0, ev.1, module_name, name))
  }
  {
    kind,
    name,
    height,
    can_grow,
    can_shrink,
    force_new_page,
    keep_together,
    visible,
    back_color,
    events,
    extra,
  }
}

///|
fn collect_section_controls(
  children : Array[SatBlock],
  section_name : String,
  module_name : String,
  file : String,
  out : Array[@report.ControlIr],
) -> Unit raise @common.IrError {
  for child in children {
    match child.tag {
      None =>
        collect_section_controls(
          child.children,
          section_name,
          module_name,
          file,
          out,
        )
      Some(tag) => {
        out.push(normalize_control(child, tag, section_name, module_name, file))
        // Controls such as TextBox may carry an attached child Label inside a nested `Begin`.
        if child.children.length() > 0 {
          collect_section_controls(
            child.children,
            section_name,
            module_name,
            file,
            out,
          )
        }
      }
    }
  }
}

///|
fn normalize_control(
  b : SatBlock,
  tag : String,
  section_name : String,
  module_name : String,
  file : String,
) -> @report.ControlIr raise @common.IrError {
  let control_type : @report.ControlType = match tag {
    "Label" => Label
    "TextBox" => TextBox
    "Line" => Line
    "Rectangle" => Rectangle
    "Image" => Image
    "CheckBox" => CheckBox
    "Subform" | "SubReport" => SubReport
    "PageBreak" => PageBreak
    "BoundObjectFrame" => BoundObjectFrame
    _ => Unknown(tag)
  }
  let mut name = ""
  let mut left = @common.Pt::from_twips(0)
  let mut top = @common.Pt::from_twips(0)
  let mut width = @common.Pt::from_twips(0)
  let mut height = @common.Pt::from_twips(0)
  let mut control_source : @expr.ExprText? = None
  let mut caption : String? = None
  let mut format : String? = None
  let mut decimal_places : Int32? = None
  let mut has_font = false
  let mut font_family = "MS Pゴシック"
  let mut font_size = 10.0
  let mut font_weight = 400
  let mut font_italic = false
  let mut font_underline = false
  let mut fore_color : @common.Color? = None
  let mut back_color : @common.Color? = None
  let mut text_align : String? = None
  let mut has_border = false
  let mut border_style = "Solid"
  let mut border_width = @common.Pt(0.5)
  let mut border_color : @common.Color? = None
  let mut can_grow = false
  let mut can_shrink = false
  let mut running_sum = "None"
  let mut hide_duplicates = false
  let mut visible = true
  let raw_events : Array[(String, String)] = []
  let extra : Map[String, String] = {}

  for kv in b.props {
    let (k, v) = kv
    match k {
      "Name" => name = sat_value_string(v)
      "Left" => left = @common.Pt::from_twips(sat_value_int(v, file, k))
      "Top" => top = @common.Pt::from_twips(sat_value_int(v, file, k))
      "Width" => width = @common.Pt::from_twips(sat_value_int(v, file, k))
      "Height" => height = @common.Pt::from_twips(sat_value_int(v, file, k))
      "ControlSource" =>
        control_source = Some(@expr.ExprText::raw_only(sat_value_string(v)))
      "Caption" => caption = Some(sat_value_string(v))
      "Format" => format = Some(sat_value_string(v))
      "DecimalPlaces" => decimal_places = Some(sat_value_int(v, file, k))
      "FontName" => {
        has_font = true
        font_family = sat_value_string(v)
      }
      "FontSize" => {
        has_font = true
        font_size = sat_value_double(v, file, k)
      }
      "FontWeight" => {
        has_font = true
        font_weight = sat_value_int(v, file, k)
      }
      "FontItalic" => {
        has_font = true
        font_italic = sat_value_bool_default_false(v)
      }
      "FontUnderline" => {
        has_font = true
        font_underline = sat_value_bool_default_false(v)
      }
      "ForeColor" =>
        fore_color = Some(
          @common.Color::from_access_long(sat_value_int(v, file, k)),
        )
      "BackColor" =>
        back_color = Some(
          @common.Color::from_access_long(sat_value_int(v, file, k)),
        )
      "TextAlign" => text_align = Some(text_align_name(v))
      "BorderStyle" => {
        has_border = true
        border_style = border_style_name(v)
      }
      "BorderWidth" => {
        has_border = true
        let bw = sat_value_int(v, file, k)
        border_width = if bw == 0 {
          @common.Pt(0.5)
        } else {
          @common.Pt(bw.to_double())
        }
      }
      "BorderColor" => {
        has_border = true
        border_color = Some(
          @common.Color::from_access_long(sat_value_int(v, file, k)),
        )
      }
      "CanGrow" => can_grow = sat_value_bool_default_false(v)
      "CanShrink" => can_shrink = sat_value_bool_default_false(v)
      "RunningSum" => running_sum = running_sum_name(v)
      "HideDuplicates" => hide_duplicates = sat_value_bool_default_false(v)
      "Visible" => visible = sat_value_bool_default_true(v)
      _ if k.has_prefix("On") => raw_events.push((k, sat_value_string(v)))
      _ => extra[k] = sat_value_string(v)
    }
  }

  let font : @common.FontSpec? = if has_font {
    Some({
      family: font_family,
      size_pt: font_size,
      weight: font_weight,
      italic: font_italic,
      underline: font_underline,
    })
  } else {
    None
  }
  let border : @report.BorderSpec? = if has_border {
    Some({ style: border_style, width: border_width, color: border_color, })
  } else {
    None
  }
  let events : Array[@report.EventBinding] = []
  for ev in raw_events {
    events.push(bind_event(ev.0, ev.1, module_name, name))
  }
  {
    name,
    control_type,
    section: section_name,
    rect: { left, top, width, height, },
    control_source,
    caption,
    format,
    decimal_places,
    font,
    fore_color,
    back_color,
    text_align,
    border,
    can_grow,
    can_shrink,
    running_sum,
    hide_duplicates,
    visible,
    events,
    extra,
  }
}

///|
fn bind_event(
  event : String,
  value : String,
  module_name : String,
  owner_name : String,
) -> @report.EventBinding {
  let handler : @report.Handler = if value == "[Event Procedure]" {
    let suffix = if event.has_prefix("On") {
      event[2:].to_string()
    } else {
      event
    }
    VbaProc(module_name~, proc_name="\{owner_name}_\{suffix}")
  } else if value.has_prefix("=") {
    Expr(@expr.ExprText::raw_only(value))
  } else {
    Macro(value)
  }
  { event, handler, }
}

///|
fn default_section_name(kind : @report.SectionKind) -> String {
  match kind {
    ReportHeader => "ReportHeader"
    PageHeader => "PageHeader"
    GroupHeader(level~) => "GroupHeader\{level}"
    Detail => "Detail"
    GroupFooter(level~) => "GroupFooter\{level}"
    PageFooter => "PageFooter"
    ReportFooter => "ReportFooter"
  }
}

///|
/// Microsoft Learn `TextBox.TextAlign`: 0=General, 1=Left, 2=Center, 3=Right, 4=Distribute.
fn text_align_name(v : SatValue) -> String {
  match sat_value_string(v) {
    "0" => "General"
    "1" => "Left"
    "2" => "Center"
    "3" => "Right"
    "4" => "Distribute"
    other => other
  }
}

///|
fn border_style_name(v : SatValue) -> String {
  match sat_value_string(v) {
    "0" => "Transparent"
    "1" => "Solid"
    "2" => "Dash"
    "3" => "ShortDash"
    "4" => "Dot"
    "5" => "DashDot"
    other => other
  }
}

///|
fn force_new_page_name(v : SatValue) -> String {
  match sat_value_string(v) {
    "0" => "None"
    "1" => "BeforeSection"
    "2" => "AfterSection"
    "3" => "BeforeAndAfter"
    other => other
  }
}

///|
fn running_sum_name(v : SatValue) -> String {
  match sat_value_string(v) {
    "0" => "None"
    "1" => "OverGroup"
    "2" => "OverAll"
    other => other
  }
}

///|
fn sat_value_string(v : SatValue) -> String {
  match v {
    Str(s) | Num(s) | Ident(s) => s
    Binary(_) => "<binary>"
  }
}

///|
fn sat_value_int(
  v : SatValue,
  file : String,
  key : String,
) -> Int32 raise @common.IrError {
  let s = sat_value_string(v)
  @string.parse_int(s) catch {
    _ => raise @common.Invalid("\{file}: \{key} expected integer, got \{s}")
  }
}

///|
fn sat_value_double(
  v : SatValue,
  file : String,
  key : String,
) -> Double raise @common.IrError {
  let s = sat_value_string(v)
  @string.parse_double(s) catch {
    _ => raise @common.Invalid("\{file}: \{key} expected number, got \{s}")
  }
}

///|
/// For Access boolean properties whose default is False (`CanGrow`, `CanShrink`, ...):
/// `NotDefault` means `true`.
fn sat_value_bool_default_false(v : SatValue) -> Bool {
  match sat_value_string(v) {
    "NotDefault" | "True" | "true" | "-1" | "1" => true
    _ => false
  }
}

///|
/// For Access boolean properties whose default is True (`Visible`):
/// `NotDefault` means `false`.
fn sat_value_bool_default_true(v : SatValue) -> Bool {
  match sat_value_string(v) {
    "NotDefault" | "False" | "false" | "0" => false
    _ => true
  }
}

///|
fn read_i32_le(bs : Bytes, off : Int32) -> Int32 {
  let b0 = bs[off].to_int()
  let b1 = bs[off + 1].to_int()
  let b2 = bs[off + 2].to_int()
  let b3 = bs[off + 3].to_int()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
pub fn parse_form(
  _text : String,
  file~ : String,
) -> @form.FormIr raise @common.IrError {
  raise @common.NotImplemented(feature="saveastext.parse_form(\{file})")
}
