///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "access epoch and known dates" {
  // Microsoft OLE Automation DATE: 0.0 = 1899-12-30, 2.0 = 1900-01-01, 25569.0 = 1970-01-01.
  assert_eq(serial_to_iso(0.0), "1899-12-30T00:00:00")
  assert_eq(serial_to_iso(2.0), "1900-01-01T00:00:00")
  assert_eq(serial_to_iso(25569.0), "1970-01-01T00:00:00")
  assert_eq(serial_to_iso(46364.0), "2026-12-08T00:00:00")
  assert_eq(serial_to_iso(46364.5), "2026-12-08T12:00:00")
  // Negative serial: integer part is signed days, fractional magnitude is forward time of day.
  assert_eq(serial_to_iso(-1.25), "1899-12-29T06:00:00")
  assert_eq(serial_to_iso(-1.5), "1899-12-29T12:00:00")
}

///|
test "iso to serial round-trips" {
  for
    iso in [
      "1899-12-29T06:00:00", "1899-12-30T00:00:00", "1900-01-01T00:00:00", "1970-01-01T00:00:00",
      "2024-02-29T23:59:59", "2026-11-02T00:00:00", "2026-12-08T15:30:45",
    ] {
    let s = iso_to_serial(iso)
    assert_eq(serial_to_iso(s), iso)
  }
  assert_eq(iso_to_serial("2026-12-08"), 46364.0)
}

///|
test "invalid iso dates are refused" {
  assert_true(
    attempt(() => iso_to_serial("2026-02-29")) is Err(@common.Invalid(_)),
  )
  assert_true(attempt(() => iso_to_serial("bad")) is Err(@common.Invalid(_)))
  assert_true(
    attempt(() => iso_to_serial("2026-12-08T25:00:00"))
    is Err(@common.Invalid(_)),
  )
}
