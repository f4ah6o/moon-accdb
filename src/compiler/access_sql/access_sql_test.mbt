///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
// An unimplemented stage must refuse by name, never answer a plausible wrong value
// (AGENTS.md: a wrong answer is a defect, a refusal is a backlog item).
test "compile refuses by name" {
  match attempt(() => @access_sql.compile("SELECT 1", name="q", dialect=Sqlite)) {
    Err(@common.NotImplemented(feature~)) =>
      inspect(feature, content="access_sql.compile(q)")
    _ => fail("access_sql.compile must refuse until MVP1")
  }
}
