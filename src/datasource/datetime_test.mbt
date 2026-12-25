///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "date conversion refuses until implemented" {
  assert_true(
    attempt(() => @datasource.serial_to_iso(0.0)) is Err(@common.NotImplemented(..)),
  )
  assert_true(
    attempt(() => @datasource.iso_to_serial("1899-12-30"))
    is Err(@common.NotImplemented(..)),
  )
}
