///|
fn[T] attempt(f : () -> T raise @common.IrError) -> Result[T, @common.IrError] {
  Ok(f()) catch {
    e => Err(e)
  }
}

///|
test "object name escaping is reversible" {
  for
    name in [
      "R_受注明細書", "a/b", "a\\b", "x:y*z?\"<>|", "100%", "%2F", "", "plain",
      "受注/明細:2026",
    ] {
    assert_eq(@baccdb.unescape_object_name(@baccdb.escape_object_name(name)), name)
  }
}

///|
test "escaped names are path safe" {
  let e = @baccdb.escape_object_name("a/b\\c:d*e?f\"g<h>i|j")
  for c in e {
    assert_false("/\\:*?\"<>|".contains_char(c))
  }
  inspect(@baccdb.escape_object_name("a/b"), content="a%2Fb")
  // Japanese stays readable in the path.
  inspect(
    @baccdb.report_path("R_受注明細書"),
    content="reports/R_受注明細書.report.json",
  )
}

///|
test "manifest check" {
  let m : @baccdb.Manifest = {
    format: "baccdb",
    format_version: 1,
    app_name: "a",
    source: { accdb_file: "a.accdb", extractor: "x", extractor_version: "0", },
    startup: None,
    datasource: Memory,
    objects: [],
    assets: [],
  }
  m.check()
  assert_true(attempt(() => { ..m, format: "zip", }.check()) is Err(_))
  match attempt(() => { ..m, format_version: 9, }.check()) {
    Err(@common.VersionMismatch(..)) => ()
    _ => fail("format_version 9 must be refused")
  }
}
