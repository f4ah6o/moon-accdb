///|
/// Microsoft OLE Automation / Access `DATE` serial value to ISO-8601.
/// Epoch is 1899-12-30T00:00:00 (serial 0.0). Per Microsoft Learn DATE semantics,
/// for negative serials the integer part is signed days before 1899-12-30 while
/// the fractional part's magnitude is the forward time-of-day within that date
/// (e.g. -1.25 is 1899-12-29T06:00:00, not 1899-12-28T18:00:00).
pub fn serial_to_iso(serial : Double) -> String raise @common.IrError {
  if serial.is_nan() || serial.is_inf() {
    raise @common.Invalid("datetime.serial_to_iso: non-finite serial")
  }
  let days_part = serial.trunc()
  let frac = (serial - days_part).abs()
  let mut total_secs = (frac * 86400.0).round().to_int()
  let mut day_offset = days_part.to_int64()
  if total_secs >= 86400 {
    total_secs = 0
    day_offset = day_offset + 1L
  }
  // 1899-12-30 is civil day -25569 relative to 1970-01-01 (Unix epoch).
  let unix_days = day_offset - 25569L
  let (year, month, day) = civil_from_days(unix_days)
  let hour = total_secs / 3600
  let minute = total_secs % 3600 / 60
  let second = total_secs % 60
  "\{pad4(year)}-\{pad2(month)}-\{pad2(day)}T\{pad2(hour)}:\{pad2(minute)}:\{pad2(second)}"
}

///|
/// ISO-8601 (`YYYY-MM-DD` or `YYYY-MM-DDTHH:MM:SS` / `YYYY-MM-DD HH:MM:SS`) to
/// Access OLE Automation `DATE` serial value.
pub fn iso_to_serial(iso : String) -> Double raise @common.IrError {
  let chars = iso.to_array()
  if chars.length() < 10 || chars[4] != '-' || chars[7] != '-' {
    raise @common.Invalid("datetime.iso_to_serial: invalid ISO date \{iso}")
  }
  let year = parse_uint_slice(chars, 0, 4, iso)
  let month = parse_uint_slice(chars, 5, 7, iso)
  let day = parse_uint_slice(chars, 8, 10, iso)
  if month < 1 || month > 12 || day < 1 || day > days_in_month(year, month) {
    raise @common.Invalid("datetime.iso_to_serial: out-of-range date \{iso}")
  }
  let mut hour = 0
  let mut minute = 0
  let mut second = 0
  if chars.length() > 10 {
    if chars.length() != 19 ||
      (chars[10] != 'T' && chars[10] != ' ') ||
      chars[13] != ':' ||
      chars[16] != ':' {
      raise @common.Invalid(
        "datetime.iso_to_serial: invalid ISO timestamp \{iso}",
      )
    }
    hour = parse_uint_slice(chars, 11, 13, iso)
    minute = parse_uint_slice(chars, 14, 16, iso)
    second = parse_uint_slice(chars, 17, 19, iso)
    if hour > 23 || minute > 59 || second > 59 {
      raise @common.Invalid("datetime.iso_to_serial: out-of-range time \{iso}")
    }
  }
  let unix_days = days_from_civil(year, month, day)
  let day_offset = (unix_days + 25569L).to_double()
  let frac = (hour * 3600 + minute * 60 + second).to_double() / 86400.0
  if day_offset < 0.0 {
    day_offset - frac
  } else {
    day_offset + frac
  }
}

///|
/// Howard Hinnant's proleptic Gregorian algorithm: days since 1970-01-01.
fn days_from_civil(year : Int32, month : Int32, day : Int32) -> Int64 {
  let y = (if month <= 2 { year - 1 } else { year }).to_int64()
  let era = (if y >= 0L { y } else { y - 399L }) / 400L
  let yoe = y - era * 400L
  let m = month.to_int64()
  let d = day.to_int64()
  let doy = (153L * (if m > 2L { m - 3L } else { m + 9L }) + 2L) / 5L + d - 1L
  let doe = yoe * 365L + yoe / 4L - yoe / 100L + doy
  era * 146097L + doe - 719468L
}

///|
fn civil_from_days(z_in : Int64) -> (Int32, Int32, Int32) {
  let z = z_in + 719468L
  let era = (if z >= 0L { z } else { z - 146096L }) / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let y = yoe + era * 400L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let year = if m <= 2L { y + 1L } else { y }
  (year.to_int(), m.to_int(), d.to_int())
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 =>
      if (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 {
        29
      } else {
        28
      }
    _ => 0
  }
}

///|
fn parse_uint_slice(
  chars : Array[Char],
  start : Int32,
  end : Int32,
  orig : String,
) -> Int32 raise @common.IrError {
  let mut acc = 0
  for i = start; i < end; i = i + 1 {
    let code = chars[i].to_int()
    if code < 48 || code > 57 {
      raise @common.Invalid("datetime.iso_to_serial: bad digit in \{orig}")
    }
    acc = acc * 10 + (code - 48)
  }
  acc
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn pad4(n : Int32) -> String {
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
