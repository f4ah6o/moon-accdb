///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "parse_module refuses by name" {
  match
    attempt(() => @vba.parse_module("Sub A()\nEnd Sub", name="M", kind=Standard)) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="vba.parse_module(M)")
    _ => fail("parse_module must refuse until MVP2")
  }
}
