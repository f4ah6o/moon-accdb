///|
/// One parameterized SQLite statement produced by the bundler for populating
/// `db/data.sqlite`.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct SqliteSeedStmt {
  sql : String
  params : Array[@datasource.Value]
}

///|
/// In-memory representation of a `raw_dump/` directory passed into the OS-independent
/// MoonBit bundler. Reading the files off disk stays in the thin CLI/Node wrapper.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct RawDumpInput {
  app_name : String
  accdb_file : String
  schema_json : String
  /// Map of table name -> raw JSONL text (`data/<table>.jsonl`).
  data_jsonl : Map[String, String]
  /// Map of query name -> Access SQL text (`queries/<name>.sql`).
  queries_sql : Map[String, String]
  /// Map of report name -> SaveAsText text (`reports/<name>.txt`).
  reports_txt : Map[String, String]
}

///|
/// Output of `compile_raw_dump`: the unpacked `Package` (without `sqlite_bytes` yet)
/// plus the SQLite DDL and INSERT statements needed to construct `db/data.sqlite`.
pub(all) struct CompiledBundle {
  pkg : @baccdb.Package
  sqlite_ddl : Array[String]
  sqlite_inserts : Array[SqliteSeedStmt]
}

///|
/// Compile all `raw_dump/` inputs into IR objects, a `.baccdb` `Package`, and the
/// SQLite seed statements (DDL + parameterized INSERTs).
pub fn compile_raw_dump(
  input : RawDumpInput,
) -> CompiledBundle raise @common.IrError {
  let schema = @schema_compiler.compile_raw_schema(input.schema_json)
  let sqlite_ddl = @schema_compiler.to_sqlite_ddl(schema)
  let sqlite_inserts : Array[SqliteSeedStmt] = []
  let objects : Array[@common.ObjectRef] = []
  for t in schema.tables {
    objects.push({ kind: Table, name: t.name, })
    if t.link is Some(_) {
      continue
    }
    match input.data_jsonl.get(t.name) {
      Some(jsonl) =>
        for line in split_jsonl_lines(jsonl) {
          let row = @json.parse(line) catch {
            e =>
              raise @common.Invalid(
                "bundler: invalid JSONL row in \{t.name}: \{e}",
              )
          }
          let (sql, params) = @schema_compiler.jsonl_row_to_insert(t, row)
          sqlite_inserts.push({ sql, params, })
        }
      None => ()
    }
  }
  let queries : Map[String, @query.QueryIr] = {}
  let query_names = sorted_keys(input.queries_sql)
  for qname in query_names {
    let sql = input.queries_sql.get(qname).unwrap()
    let q = @access_sql.compile(sql, name=qname, dialect=Sqlite)
    queries[qname] = q
    objects.push({ kind: Query, name: qname, })
  }
  let reports : Map[String, @report.ReportIr] = {}
  let report_names = sorted_keys(input.reports_txt)
  for rname in report_names {
    let txt = input.reports_txt.get(rname).unwrap()
    let r = @saveastext.parse_report(txt, file="reports/\{rname}.txt")
    reports[rname] = r
    objects.push({ kind: Report, name: rname, })
  }
  let startup : @baccdb.StartupObject? = if report_names.length() > 0 {
    Some({ kind: Report, name: report_names[0], })
  } else {
    None
  }
  let manifest : @baccdb.Manifest = {
    format: "baccdb",
    format_version: @common.IR_VERSION,
    app_name: input.app_name,
    source: {
      accdb_file: input.accdb_file,
      extractor: "export_accdb.ps1",
      extractor_version: "0.1.0",
    },
    startup,
    datasource: SqliteOpfs(db_path=@baccdb.SQLITE_PATH),
    objects,
    assets: [],
  }
  let pkg : @baccdb.Package = {
    manifest,
    schema,
    queries,
    reports,
    forms: {},
    vba_ir: None,
    vba_exports: None,
    sqlite_bytes: None,
    assets: {},
  }
  { pkg, sqlite_ddl, sqlite_inserts, }
}

///|
/// Attach populated `db/data.sqlite` bytes to a compiled bundle and pack it into a
/// `.baccdb` ZIP container.
pub fn pack_baccdb(
  bundle : CompiledBundle,
  sqlite_bytes : Bytes,
) -> Bytes raise @common.IrError {
  let with_db : @baccdb.Package = {
    ..bundle.pkg,
    sqlite_bytes: Some(sqlite_bytes),
  }
  with_db.to_zip()
}

///|
/// Retained from Phase 0: filesystem-driven bundling lives in `scripts/build_baccdb.mjs`
/// (which supplies real SQLite bytes) and `accdbc compile-ir` (native IR output).
pub fn bundle(_raw_dump_dir : String) -> Unit raise @common.IrError {
  raise @common.NotImplemented(feature="bundler.bundle")
}

///|
fn split_jsonl_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for c in text {
    if c == '\n' || c == '\r' {
      let s = sb.to_string().trim().to_string()
      if s.length() > 0 {
        out.push(s)
      }
      sb.reset()
    } else {
      sb.write_char(c)
    }
  }
  let tail = sb.to_string().trim().to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn[V] sorted_keys(m : Map[String, V]) -> Array[String] {
  let out : Array[String] = []
  for k, _ in m {
    out.push(k)
  }
  out.sort_by(fn(a, b) { a.lexical_compare(b) })
  out
}
