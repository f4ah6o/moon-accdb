///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "query ir round trips and stays canonical" {
  let text =
    #|{"ir_version":1,"name":"Q","kind":"Select","raw_sql":"SELECT 1","params":[],"dependencies":[],"functions_used":[],"status":"Pending"}
  let out = @validate.roundtrip("Q.query.json", text)
  assert_eq(out.stringify(), text)
}

///|
test "a newer ir_version is refused before decoding" {
  let text =
    #|{"ir_version":2,"name":"Q","kind":"Select","raw_sql":"","params":[],"dependencies":[],"functions_used":[],"status":"Pending"}
  match attempt(() => @validate.roundtrip("Q.query.json", text)) {
    Err(@common.VersionMismatch(expected~, actual~)) => {
      assert_eq(expected, 1)
      assert_eq(actual, 2)
    }
    _ => fail("ir_version 2 must be refused")
  }
}

///|
test "unknown fields are not silently dropped" {
  let text =
    #|{"ir_version":1,"name":"Q","kind":"Select","raw_sql":"","params":[],"dependencies":[],"functions_used":[],"status":"Pending","surprise":1}
  assert_true(
    attempt(() => @validate.roundtrip("Q.query.json", text)) is Err(@common.Invalid(_)),
  )
}

///|
test "unknown file name is refused" {
  assert_true(
    attempt(() => @validate.roundtrip("x.txt", "{}")) is Err(@common.Invalid(_)),
  )
}
