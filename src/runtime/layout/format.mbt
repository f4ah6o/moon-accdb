///|
/// Format a `Value` according to an optional Access `Format` property.
/// Currency (`Int64` scaled by 10^4) is formatted with exact integer arithmetic
/// (never via `Double`) to avoid rounding errors.
pub fn format_value(
  val : @datasource.Value,
  fmt : String?,
) -> String raise @common.IrError {
  match val {
    Null => ""
    Bool(true) => "True"
    Bool(false) => "False"
    Text(s) =>
      match fmt {
        None | Some("") => s
        Some("yyyy/mm/dd") => format_iso_date(s, '/')
        Some("yyyy-mm-dd") => format_iso_date(s, '-')
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    Date(serial) => {
      let iso = @datasource.serial_to_iso(serial)
      match fmt {
        None | Some("") => iso
        Some("yyyy/mm/dd") => format_iso_date(iso, '/')
        Some("yyyy-mm-dd") => format_iso_date(iso, '-')
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    }
    Int(n) =>
      match fmt {
        None | Some("") => n.to_string()
        Some("#,##0") => format_int64_grouped(n)
        Some("#,##0.00") | Some("Standard") => "\{format_int64_grouped(n)}.00"
        Some("Currency") => "¥\{format_int64_grouped(n)}"
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    Currency(scaled) =>
      match fmt {
        None | Some("") => format_scaled_currency(scaled, -1, false)
        Some("#,##0") => format_scaled_currency(scaled, 0, true)
        Some("#,##0.00") | Some("Standard") =>
          format_scaled_currency(scaled, 2, true)
        Some("Currency") => "¥\{format_scaled_currency(scaled, 0, true)}"
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    Double(d) =>
      match fmt {
        None | Some("") => d.to_string()
        Some("#,##0") => format_int64_grouped(d.round().to_int64())
        Some("#,##0.00") | Some("Standard") => {
          let scaled = (d * 10000.0).round().to_int64()
          format_scaled_currency(scaled, 2, true)
        }
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    Decimal(s) =>
      match fmt {
        None | Some("") => s
        Some(other) =>
          raise @common.NotSupported(feature="format(\{other})", at=None)
      }
    Guid(s) => s
    Blob(_) => "<binary>"
  }
}

///|
fn format_iso_date(iso : String, sep : Char) -> String {
  let chars = iso.to_array()
  if chars.length() >= 10 && chars[4] == '-' && chars[7] == '-' {
    let y = iso[:4].to_string()
    let m = iso[5:7].to_string()
    let d = iso[8:10].to_string()
    "\{y}\{sep}\{m}\{sep}\{d}"
  } else {
    iso
  }
}

///|
/// Format an `Int64` with `,` thousands separators.
fn format_int64_grouped(n : Int64) -> String {
  let neg = n < 0L
  let raw = if neg { (-n).to_string() } else { n.to_string() }
  let chars = raw.to_array()
  let len = chars.length()
  let sb = StringBuilder()
  if neg {
    sb.write_char('-')
  }
  for i = 0; i < len; i = i + 1 {
    if i > 0 && (len - i) % 3 == 0 {
      sb.write_char(',')
    }
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// Format a Currency value scaled by 10^4 with `decimals` fractional digits
/// (`decimals == -1` trims trailing fractional zeros; `0` rounds half-away-from-zero
/// to whole units; `2` rounds to 2 fractional digits).
fn format_scaled_currency(
  scaled : Int64,
  decimals : Int32,
  grouped : Bool,
) -> String {
  let neg = scaled < 0L
  let abs_v = if neg { -scaled } else { scaled }
  let sign = if neg { "-" } else { "" }
  if decimals == 0 {
    let rounded = (abs_v + 5000L) / 10000L
    let s = if grouped {
      format_int64_grouped(rounded)
    } else {
      rounded.to_string()
    }
    return "\{sign}\{s}"
  }
  if decimals == 2 {
    let cents = (abs_v + 50L) / 100L
    let whole = cents / 100L
    let frac = (cents % 100L).to_int()
    let w_s = if grouped {
      format_int64_grouped(whole)
    } else {
      whole.to_string()
    }
    let f_s = if frac < 10 { "0\{frac}" } else { "\{frac}" }
    return "\{sign}\{w_s}.\{f_s}"
  }
  let whole = abs_v / 10000L
  let frac = (abs_v % 10000L).to_int()
  let w_s = if grouped {
    format_int64_grouped(whole)
  } else {
    whole.to_string()
  }
  if frac == 0 {
    return "\{sign}\{w_s}"
  }
  let f4 = pad4_digits(frac)
  // Trim trailing zeros
  let chars = f4.to_array()
  let mut end = 4
  while end > 0 && chars[end - 1] == '0' {
    end = end - 1
  }
  let sb = StringBuilder()
  sb.write_string(sign)
  sb.write_string(w_s)
  sb.write_char('.')
  for i = 0; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn pad4_digits(n : Int32) -> String {
  if n < 10 {
    "000\{n}"
  } else if n < 100 {
    "00\{n}"
  } else if n < 1000 {
    "0\{n}"
  } else {
    "\{n}"
  }
}
