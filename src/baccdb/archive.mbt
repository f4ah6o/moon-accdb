///|
/// An unpacked `.baccdb` package (ZIP container in docs/baccdb-format.md).
pub(all) struct Package {
  manifest : Manifest
  schema : @schema.SchemaIr
  queries : Map[String, @query.QueryIr]
  reports : Map[String, @report.ReportIr]
  forms : Map[String, @form.FormIr]
  vba_ir : @vba.VbaIr?
  vba_exports : @vba.VbaExports?
  sqlite_bytes : Bytes?
  assets : Map[String, Bytes]
}

///|
/// Serialize a `Package` into a `.baccdb` ZIP byte array.
pub fn Package::to_zip(self : Package) -> Bytes raise @common.IrError {
  self.manifest.check()
  @common.check_version(self.schema.ir_version)
  let archive = @zip.Archive()
  insert_json(archive, MANIFEST_PATH, ToJson::to_json(self.manifest))
  insert_json(archive, SCHEMA_PATH, ToJson::to_json(self.schema))
  match self.sqlite_bytes {
    Some(bs) => archive.insert(SQLITE_PATH, bs[:], compression=@zip.Store)
    None => ()
  }
  for name, q in self.queries {
    @common.check_version(q.ir_version)
    insert_json(archive, query_path(name), ToJson::to_json(q))
  }
  for name, r in self.reports {
    @common.check_version(r.ir_version)
    insert_json(archive, report_path(name), ToJson::to_json(r))
  }
  for name, f in self.forms {
    @common.check_version(f.ir_version)
    insert_json(archive, form_path(name), ToJson::to_json(f))
  }
  match self.vba_ir {
    Some(v) => {
      @common.check_version(v.ir_version)
      insert_json(archive, VBA_IR_PATH, ToJson::to_json(v))
    }
    None => ()
  }
  match self.vba_exports {
    Some(e) => {
      @common.check_version(e.ir_version)
      insert_json(archive, VBA_EXPORTS_PATH, ToJson::to_json(e))
    }
    None => ()
  }
  for asset_name, data in self.assets {
    archive.insert("assets/\{asset_name}", data[:], compression=@zip.Store)
  }
  @zip.write(archive) catch {
    e => raise @common.Invalid("baccdb.to_zip failed: \{e}")
  }
}

///|
/// Unpack a `.baccdb` ZIP byte array and verify `manifest.format`, `format_version`,
/// and every contained IR file's `ir_version`.
pub fn Package::from_zip(data : Bytes) -> Package raise @common.IrError {
  let archive = @zip.read_all(data[:]) catch {
    e => raise @common.Invalid("baccdb.from_zip: invalid ZIP: \{e}")
  }
  let manifest : Manifest = decode_required_entry(archive, MANIFEST_PATH)
  manifest.check()
  let schema : @schema.SchemaIr = decode_required_entry(archive, SCHEMA_PATH)
  @common.check_version(schema.ir_version)
  let sqlite_bytes : Bytes? = archive
    .get(SQLITE_PATH)
    .map(fn(v) { v.to_bytes() })
  let queries : Map[String, @query.QueryIr] = {}
  let reports : Map[String, @report.ReportIr] = {}
  let forms : Map[String, @form.FormIr] = {}
  let mut vba_ir : @vba.VbaIr? = None
  let mut vba_exports : @vba.VbaExports? = None
  let assets : Map[String, Bytes] = {}
  for entry in archive.entries() {
    let path = entry.name()
    if path == MANIFEST_PATH || path == SCHEMA_PATH || path == SQLITE_PATH {
      continue
    }
    if path == VBA_IR_PATH {
      let v : @vba.VbaIr = decode_bytes(path, entry.data())
      @common.check_version(v.ir_version)
      vba_ir = Some(v)
    } else if path == VBA_EXPORTS_PATH {
      let e : @vba.VbaExports = decode_bytes(path, entry.data())
      @common.check_version(e.ir_version)
      vba_exports = Some(e)
    } else if path.has_prefix("queries/") && path.has_suffix(".query.json") {
      let q : @query.QueryIr = decode_bytes(path, entry.data())
      @common.check_version(q.ir_version)
      queries[q.name] = q
    } else if path.has_prefix("reports/") && path.has_suffix(".report.json") {
      let r : @report.ReportIr = decode_bytes(path, entry.data())
      @common.check_version(r.ir_version)
      reports[r.name] = r
    } else if path.has_prefix("forms/") && path.has_suffix(".form.json") {
      let f : @form.FormIr = decode_bytes(path, entry.data())
      @common.check_version(f.ir_version)
      forms[f.name] = f
    } else if path.has_prefix("assets/") {
      let asset_name = path[7:].to_string()
      if asset_name.length() > 0 {
        assets[asset_name] = entry.data().to_bytes()
      }
    }
  }
  {
    manifest,
    schema,
    queries,
    reports,
    forms,
    vba_ir,
    vba_exports,
    sqlite_bytes,
    assets,
  }
}

///|
fn insert_json(archive : @zip.Archive, path : String, j : Json) -> Unit {
  let bytes = @utf8.encode(j.stringify(indent=2) + "\n")
  archive.insert(path, bytes[:], compression=@zip.Deflate)
}

///|
fn[T : @json.FromJson] decode_required_entry(
  archive : @zip.Archive,
  path : String,
) -> T raise @common.IrError {
  match archive.get(path) {
    Some(view) => decode_bytes(path, view)
    None => raise @common.Invalid("baccdb.from_zip: missing \{path}")
  }
}

///|
fn[T : @json.FromJson] decode_bytes(
  path : String,
  view : BytesView,
) -> T raise @common.IrError {
  let text = @utf8.decode(view) catch {
    _ => raise @common.Invalid("baccdb.from_zip: invalid UTF-8 in \{path}")
  }
  let j = @json.parse(text) catch {
    e => raise @common.Invalid("baccdb.from_zip: invalid JSON in \{path}: \{e}")
  }
  @json.from_json(j) catch {
    e => raise @common.Invalid("baccdb.from_zip: schema error in \{path}: \{e}")
  }
}
