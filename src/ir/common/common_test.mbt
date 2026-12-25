///|
test "twips to pt is exact and reversible" {
  // 1 inch = 1440 twips = 72 pt; the whole point of choosing pt (ADR-0006).
  assert_eq(@common.Pt::from_twips(1440), Pt(72.0))
  for t in [0, 1, 7, 567, 10206, 11906, 16838, -240] {
    assert_eq(@common.Pt::from_twips(t).to_twips(), t)
  }
}

///|
test "A4 width in mm" {
  let mm = @common.Pt::from_twips(11906).to_mm()
  assert_true((mm - 210.0).abs() < 0.05)
}

///|
test "access colour long is BGR" {
  // Access stores RGB(255, 0, 0) as 0x0000FF.
  let red = @common.Color::from_access_long(255)
  assert_eq(red, { r: 255, g: 0, b: 0, })
  assert_eq(red.to_access_long(), 255)
  let c : @common.Color = { r: 1, g: 2, b: 3, }
  assert_eq(@common.Color::from_access_long(c.to_access_long()), c)
}

///|
test "pt json is a bare number" {
  inspect(ToJson::to_json(@common.Pt(12.5)).stringify(), content="12.5")
  let back : @common.Pt = @json.from_json(ToJson::to_json(@common.Pt(12.5)))
  assert_eq(back, Pt(12.5))
}

///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "ir version mismatch is refused" {
  @common.check_version(@common.IR_VERSION)
  match attempt(() => @common.check_version(@common.IR_VERSION + 1)) {
    Err(VersionMismatch(expected~, actual~)) => {
      assert_eq(expected, @common.IR_VERSION)
      assert_eq(actual, @common.IR_VERSION + 1)
    }
    _ => fail("a different ir_version must be refused")
  }
}
