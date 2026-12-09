///|
/// Plain result returned by `accdb_pack_baccdb` across the JS FFI.
pub(all) struct PackJsResult {
  ok : Bool
  error : String
  zip : Bytes
}

///|
/// Plain result returned by `accdb_open_package` across the JS FFI.
pub(all) struct OpenJsResult {
  ok : Bool
  error : String
  meta_json : String
  sqlite_bytes : Bytes
}

///|
let active_package : Ref[@baccdb.Package?] = { val: None, }

///|
fn empty_bytes() -> Bytes {
  Bytes::from_array([])
}

///|
fn error_code(e : Error) -> String {
  match e {
    @common.NotImplemented(_) => "NOT_IMPLEMENTED"
    @common.NotSupported(_) => "NOT_SUPPORTED"
    @common.VersionMismatch(_) => "VERSION_MISMATCH"
    @common.Invalid(_) => "INVALID"
    _ => "ERROR"
  }
}

///|
/// Compile a `RawDumpInput` JSON string and return `{ ok, ddl, inserts }` as JSON so
/// the Node bundler can seed a real `db/data.sqlite` before calling `accdb_pack_baccdb`.
#export_name("accdb_prepare_bundle")
pub fn accdb_prepare_bundle(raw_dump_json : String) -> String {
  try {
    let j = @json.parse(raw_dump_json)
    let input : @bundler.RawDumpInput = @json.from_json(j)
    let compiled = @bundler.compile_raw_dump(input)
    let inserts_json : Array[Json] = []
    for ins in compiled.sqlite_inserts {
      let bind_vals : Array[Json] = []
      for v in ins.params {
        bind_vals.push(value_to_sqlite_json(v))
      }
      let obj : Map[String, Json] = Map([])
      obj["sql"] = Json::string(ins.sql)
      obj["params"] = Json::array(bind_vals)
      inserts_json.push(Json::object(obj))
    }
    let root : Map[String, Json] = Map([])
    root["ok"] = Json::boolean(true)
    root["ddl"] = Json::array(
      compiled.sqlite_ddl.map(fn(s) { Json::string(s) }),
    )
    root["inserts"] = Json::array(inserts_json)
    Json::object(root).stringify()
  } catch {
    e => {
      let root : Map[String, Json] = Map([])
      root["ok"] = Json::boolean(false)
      root["code"] = Json::string(error_code(e))
      root["error"] = Json::string(@validate.describe_error(e))
      Json::object(root).stringify()
    }
  }
}

///|
/// Compile `raw_dump_json`, attach the populated `sqlite_bytes`, and pack `.baccdb` ZIP.
#export_name("accdb_pack_baccdb")
pub fn accdb_pack_baccdb(
  raw_dump_json : String,
  sqlite_bytes : Bytes,
) -> PackJsResult {
  try {
    let j = @json.parse(raw_dump_json)
    let input : @bundler.RawDumpInput = @json.from_json(j)
    let compiled = @bundler.compile_raw_dump(input)
    let zip = @bundler.pack_baccdb(compiled, sqlite_bytes)
    { ok: true, error: "", zip, }
  } catch {
    e => { ok: false, error: @validate.describe_error(e), zip: empty_bytes(), }
  }
}

///|
/// Unpack a `.baccdb` ZIP, retain it as the active package in this Worker/process,
/// and return manifest/report/query metadata plus the embedded `db/data.sqlite` bytes.
#export_name("accdb_open_package")
pub fn accdb_open_package(zip_bytes : Bytes) -> OpenJsResult {
  try {
    let pkg = @baccdb.Package::from_zip(zip_bytes)
    active_package.val = Some(pkg)
    let reports_meta : Array[Json] = []
    let rnames : Array[String] = []
    for k, _ in pkg.reports {
      rnames.push(k)
    }
    rnames.sort_by(fn(a, b) { a.lexical_compare(b) })
    for rname in rnames {
      let r = pkg.reports.get(rname).unwrap()
      let params_arr : Array[Json] = []
      match pkg.queries.get(r.record_source) {
        Some(q) =>
          for p in q.params {
            params_arr.push(ToJson::to_json(p))
          }
        None => ()
      }
      let rm : Map[String, Json] = Map::new()
      rm["name"] = Json::string(r.name)
      rm["record_source"] = Json::string(r.record_source)
      rm["params"] = Json::array(params_arr)
      reports_meta.push(Json::object(rm))
    }
    let meta : Map[String, Json] = Map::new()
    meta["manifest"] = ToJson::to_json(pkg.manifest)
    meta["reports"] = Json::array(reports_meta)
    {
      ok: true,
      error: "",
      meta_json: Json::object(meta).stringify(),
      sqlite_bytes: pkg.sqlite_bytes.unwrap_or(empty_bytes()),
    }
  } catch {
    e =>
      {
        ok: false,
        error: @validate.describe_error(e),
        meta_json: "",
        sqlite_bytes: empty_bytes(),
      }
  }
}

///|
/// Adapter that delegates synchronous `DataSource::query` calls to a JS callback
/// `(sql, params_json) -> result_set_json` backed by SQLite (OPFS in Worker, node:sqlite in Node).
priv struct JsCallbackDataSource {
  query_cb : (String, String) -> String
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn dialect(_self) {
  @datasource.Sqlite
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn query(
  self,
  sql,
  params,
) {
  let p_json = Json::array(params.map(value_to_sqlite_json)).stringify()
  let raw = (self.query_cb)(sql, p_json)
  let parsed = @json.parse(raw) catch {
    e =>
      raise @datasource.Sql(
        code="BRIDGE_JSON",
        message="invalid JSON from SQLite adapter: \{e}",
      )
  }
  match parsed {
    Object(obj) =>
      match obj.get("error") {
        Some(String(err)) if err.length() > 0 =>
          raise @datasource.Sql(code="SQLITE", message=err)
        _ => {
          let cols : Array[@datasource.ColumnMeta] = []
          match obj.get("columns") {
            Some(Array(cs)) =>
              for c in cs {
                match c {
                  String(name) => cols.push({ name, declared_type: None, })
                  _ => ()
                }
              }
            _ => ()
          }
          let rows : Array[Array[@datasource.Value]] = []
          match obj.get("rows") {
            Some(Array(rs)) =>
              for r in rs {
                match r {
                  Array(cells) => {
                    let row : Array[@datasource.Value] = []
                    for cell in cells {
                      row.push(json_cell_to_value(cell))
                    }
                    rows.push(row)
                  }
                  _ => ()
                }
              }
            _ => ()
          }
          { columns: cols, rows, }
        }
      }
    _ =>
      raise @datasource.Sql(
        code="BRIDGE_SHAPE",
        message="expected object from SQLite adapter",
      )
  }
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn exec(
  _self,
  sql,
  _params,
) {
  raise @datasource.Unsupported("JsCallbackDataSource.exec(\{sql})")
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn begin(_self) {
  ()
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn commit(_self) {
  ()
}

///|
impl @datasource.DataSource for JsCallbackDataSource with fn rollback(_self) {
  ()
}

///|
/// Run a report from the active `.baccdb` package using the supplied synchronous SQLite
/// callback, returning JSON `{ ok, display_list, svgs, bdf_diagram }` or `{ ok: false, code, error }`.
#export_name("accdb_run_report")
pub fn accdb_run_report(
  report_name : String,
  params_json : String,
  query_cb : (String, String) -> String,
) -> String {
  try {
    let pkg = match active_package.val {
      Some(p) => p
      None => raise @common.Invalid("no .baccdb package is currently open")
    }
    let report = match pkg.reports.get(report_name) {
      Some(r) => r
      None => raise @common.Invalid("report not found: \{report_name}")
    }
    let params = parse_runtime_params(params_json)
    let ds : JsCallbackDataSource = { query_cb, }
    let dl : @display.DisplayList = @layout.layout_with_context(
      report,
      pkg.queries,
      ds,
      schema=pkg.schema,
      params~,
    )
    let svgs : Array[Json] = []
    for page in dl.pages {
      svgs.push(Json::string(@svg.page_to_svg(page)))
    }
    let bdf_diagram = @pdf_bdf.to_bdf_diagram_json(dl)
    let root : Map[String, Json] = Map::new()
    root["ok"] = Json::boolean(true)
    root["display_list"] = ToJson::to_json(dl)
    root["svgs"] = Json::array(svgs)
    root["bdf_diagram"] = bdf_diagram
    Json::object(root).stringify()
  } catch {
    e => {
      let root : Map[String, Json] = Map::new()
      root["ok"] = Json::boolean(false)
      root["code"] = Json::string(error_code(e))
      root["error"] = Json::string(@validate.describe_error(e))
      Json::object(root).stringify()
    }
  }
}

///|
fn parse_runtime_params(
  params_json : String,
) -> Map[String, @datasource.Value] raise @common.IrError {
  let out : Map[String, @datasource.Value] = Map::new()
  let trimmed = params_json.trim().to_string()
  if trimmed.length() == 0 {
    return out
  }
  let parsed = @json.parse(trimmed) catch {
    e => raise @common.Invalid("invalid params JSON: \{e}")
  }
  match parsed {
    Object(m) =>
      for k, v in m {
        out[k] = json_cell_to_value(v)
      }
    _ => raise @common.Invalid("params JSON must be an object")
  }
  out
}

///|
fn value_to_sqlite_json(v : @datasource.Value) -> Json {
  match v {
    Null => Json::null()
    Bool(true) => Json::number(1.0)
    Bool(false) => Json::number(0.0)
    Int(n) => Json::number(n.to_double())
    Currency(n) => Json::number(n.to_double())
    Double(d) => Json::number(d)
    Text(s) | Decimal(s) | Guid(s) => Json::string(s)
    Date(d) => Json::number(d)
    Blob(_) => Json::null()
  }
}

///|
fn json_cell_to_value(j : Json) -> @datasource.Value {
  match j {
    Null => Null
    True => Bool(true)
    False => Bool(false)
    String(s) => Text(s)
    Number(n, ..) =>
      if n.trunc() == n && n >= -9007199254740991.0 && n <= 9007199254740991.0 {
        Int(n.to_int64())
      } else {
        Double(n)
      }
    _ => Text(j.stringify())
  }
}
