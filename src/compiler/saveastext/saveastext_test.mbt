///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "parse_report refuses by name" {
  match attempt(() => @saveastext.parse_report("Begin Report\nEnd", file="r.txt")) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="saveastext.parse_report(r.txt)")
    _ => fail("parse_report must refuse until MVP1")
  }
}
