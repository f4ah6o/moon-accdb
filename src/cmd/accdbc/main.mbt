///|
/// `accdbc` CLI:
/// - `accdbc version`
/// - `accdbc validate <ir.json>`
/// - `accdbc compile-ir <raw_dump_dir> <out_dir>`
async fn main {
  let args = @env.args()
  match args {
    [_, "version"] => println("accdbc 0.1.0 (mvp1)")
    [_, "validate", path] =>
      try {
        let text = @fs.read_text(path)
        ignore(@validate.roundtrip(path, text))
        println("ok: \{path}")
      } catch {
        e => {
          eprintln("accdbc: \{path}: \{@validate.describe_error(e)}")
          @env.exit(1)
        }
      }
    [_, "compile-ir", raw_dir, out_dir] =>
      try {
        compile_dir(raw_dir, out_dir)
        println("compiled IR: \{raw_dir} -> \{out_dir}")
      } catch {
        e => {
          eprintln("accdbc: compile-ir: \{@validate.describe_error(e)}")
          @env.exit(1)
        }
      }
    _ => {
      eprintln(
        "usage: accdbc version | validate <ir.json> | compile-ir <raw_dump_dir> <out_dir>",
      )
      @env.exit(2)
    }
  }
}

///|
async fn compile_dir(raw_dir : String, out_dir : String) -> Unit {
  let schema_json = @fs.read_text("\{raw_dir}/schema.json")
  let data_jsonl : Map[String, String] = {}
  let data_dir = "\{raw_dir}/data"
  if @fs.exists(data_dir) {
    for name in @fs.readdir(data_dir, sort=true) {
      if name.has_suffix(".jsonl") {
        let stem = name[:name.length() - 6].to_string()
        data_jsonl[stem] = @fs.read_text("\{data_dir}/\{name}")
      }
    }
  }
  let queries_sql : Map[String, String] = {}
  let queries_dir = "\{raw_dir}/queries"
  if @fs.exists(queries_dir) {
    for name in @fs.readdir(queries_dir, sort=true) {
      if name.has_suffix(".sql") {
        let stem = name[:name.length() - 4].to_string()
        queries_sql[stem] = @fs.read_text("\{queries_dir}/\{name}")
      }
    }
  }
  let reports_txt : Map[String, String] = {}
  let reports_dir = "\{raw_dir}/reports"
  if @fs.exists(reports_dir) {
    for name in @fs.readdir(reports_dir, sort=true) {
      if name.has_suffix(".txt") {
        let stem = name[:name.length() - 4].to_string()
        reports_txt[stem] = @fs.read_text("\{reports_dir}/\{name}")
      }
    }
  }
  let app_name = basename(raw_dir)
  let compiled = @bundler.compile_raw_dump({
    app_name,
    accdb_file: "\{app_name}.accdb",
    schema_json,
    data_jsonl,
    queries_sql,
    reports_txt,
  })
  @fs.mkdir("\{out_dir}/db", recursive=true, allow_existing=true)
  @fs.mkdir("\{out_dir}/queries", recursive=true, allow_existing=true)
  @fs.mkdir("\{out_dir}/reports", recursive=true, allow_existing=true)
  write_json(
    "\{out_dir}/\{@baccdb.MANIFEST_PATH}",
    ToJson::to_json(compiled.pkg.manifest),
  )
  write_json(
    "\{out_dir}/\{@baccdb.SCHEMA_PATH}",
    ToJson::to_json(compiled.pkg.schema),
  )
  for name, q in compiled.pkg.queries {
    write_json("\{out_dir}/\{@baccdb.query_path(name)}", ToJson::to_json(q))
  }
  for name, r in compiled.pkg.reports {
    write_json("\{out_dir}/\{@baccdb.report_path(name)}", ToJson::to_json(r))
  }
}

///|
async fn write_json(path : String, j : Json) -> Unit {
  @fs.write_text(path, j.stringify(indent=2) + "\n")
}

///|
fn basename(path : String) -> String {
  let trimmed = if path.has_suffix("/") && path.length() > 1 {
    path[:path.length() - 1].to_string()
  } else {
    path
  }
  let chars = trimmed.to_array()
  let mut last_sep = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '/' || chars[i] == '\\' {
      last_sep = i
    }
  }
  trimmed[last_sep + 1:].to_string()
}
