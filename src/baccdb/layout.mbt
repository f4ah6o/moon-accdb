///|
pub const SCHEMA_PATH : String = "db/schema.json"

///|
pub const SQLITE_PATH : String = "db/data.sqlite"

///|
pub const MANIFEST_PATH : String = "manifest.json"

///|
pub const VBA_IR_PATH : String = "vba/ir.json"

///|
pub const VBA_EXPORTS_PATH : String = "vba/exports.json"

///|
/// Access object names may contain characters a ZIP/OPFS path cannot. Escape them as
/// `%XX` over UTF-8 so the mapping is reversible; non-ASCII (Japanese) is kept as is
/// because both ZIP (UTF-8 flag) and OPFS accept it.
pub fn escape_object_name(name : String) -> String {
  let sb = StringBuilder()
  for c in name {
    match c {
      '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|' | '%' => {
        let n = c.to_int()
        sb.write_char('%')
        sb.write_char(hex_digit(n / 16))
        sb.write_char(hex_digit(n % 16))
      }
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn hex_digit(n : Int32) -> Char {
  Int32::unsafe_to_char("0123456789ABCDEF"[n].to_int())
}

///|
pub fn unescape_object_name(s : String) -> String {
  let sb = StringBuilder()
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '%' &&
      i + 2 < chars.length() + 0 &&
      i + 2 <= chars.length() - 1 {
      let hi = hex_val(chars[i + 1])
      let lo = hex_val(chars[i + 2])
      sb.write_char(Int32::unsafe_to_char(hi * 16 + lo))
      i += 3
    } else {
      sb.write_char(chars[i])
      i += 1
    }
  }
  sb.to_string()
}

///|
fn hex_val(c : Char) -> Int32 {
  let n = c.to_int()
  if n >= 48 && n <= 57 {
    n - 48
  } else {
    n - 55
  }
}

///|
pub fn query_path(name : String) -> String {
  "queries/\{escape_object_name(name)}.query.json"
}

///|
pub fn report_path(name : String) -> String {
  "reports/\{escape_object_name(name)}.report.json"
}

///|
pub fn form_path(name : String) -> String {
  "forms/\{escape_object_name(name)}.form.json"
}
