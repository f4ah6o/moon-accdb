///|
/// Decode `text` as the IR named by the file-name suffix and re-encode it. The result is
/// the canonical JSON, so a caller can diff it against the input (round-trip guard
/// against the MoonBit types and schemas/*.schema.json drifting apart).
pub fn roundtrip_raw(
  file_name : String,
  text : String,
) -> Json raise @common.IrError {
  let json = @json.parse(text) catch {
    e => raise @common.Invalid("invalid JSON in \{file_name}: \{e}")
  }
  check_declared_version(file_name, json)
  let out = if file_name.has_suffix("manifest.json") {
    dec_as(file_name, json, (None : @baccdb.Manifest?))
  } else if file_name.has_suffix(".query.json") {
    dec_as(file_name, json, (None : @query.QueryIr?))
  } else if file_name.has_suffix(".report.json") {
    dec_as(file_name, json, (None : @report.ReportIr?))
  } else if file_name.has_suffix(".form.json") {
    dec_as(file_name, json, (None : @form.FormIr?))
  } else if file_name.has_suffix("audit_report.json") {
    dec_as(file_name, json, (None : @audit.AuditReport?))
  } else if file_name.has_suffix(".display.json") {
    dec_as(file_name, json, (None : @display.DisplayList?))
  } else if file_name.has_suffix("schema.json") {
    dec_as(file_name, json, (None : @schema.SchemaIr?))
  } else if file_name.has_suffix("vba/ir.json") ||
    file_name.has_suffix("vba-ir.json") {
    dec_as(file_name, json, (None : @vba.VbaIr?))
  } else if file_name.has_suffix("exports.json") {
    dec_as(file_name, json, (None : @vba.VbaExports?))
  } else {
    raise @common.Invalid("unknown IR file name: \{file_name}")
  }
  out
}

///|
fn[T : @json.FromJson + ToJson] dec_as(
  file_name : String,
  j : Json,
  _witness : T?,
) -> Json raise @common.IrError {
  let v : T = @json.from_json(j) catch {
    e => raise @common.Invalid("\{file_name}: \{e}")
  }
  @json.ToJson::to_json(v)
}

///|
/// Decode + re-encode, then require the canonical JSON to equal the input. A mismatch
/// means a field was dropped, defaulted or renamed, i.e. the MoonBit type and the file
/// disagree.
pub fn roundtrip(
  file_name : String,
  text : String,
) -> Json raise @common.IrError {
  let original = @json.parse(text) catch {
    e => raise @common.Invalid("invalid JSON in \{file_name}: \{e}")
  }
  let out = roundtrip_raw(file_name, text)
  if out != original {
    raise @common.Invalid(
      "\{file_name}: not canonical; re-encoded form is \{out.stringify()}",
    )
  }
  out
}

///|
/// Every IR file carries `ir_version` (the manifest carries `format_version`). Reject a
/// mismatch before decoding anything else: a file from another major version can decode
/// "successfully" into a type whose meaning has changed.
fn check_declared_version(
  file_name : String,
  json : Json,
) -> Unit raise @common.IrError {
  match json {
    Object(fields) => {
      let key = if file_name.has_suffix("manifest.json") {
        "format_version"
      } else {
        "ir_version"
      }
      match fields.get(key) {
        Some(Number(n, ..)) => @common.check_version(n.to_int())
        _ => raise @common.Invalid("\{file_name}: missing numeric \{key}")
      }
    }
    _ => raise @common.Invalid("\{file_name}: top level must be an object")
  }
}

///|
pub fn describe_error(e : Error) -> String {
  match e {
    @common.Invalid(msg) => msg
    @common.VersionMismatch(expected~, actual~) =>
      "unsupported ir_version \{actual} (this build reads \{expected})"
    @common.NotImplemented(feature~) => "not implemented: \{feature}"
    @common.NotSupported(feature~, ..) => "not supported: \{feature}"
    _ => e.to_string()
  }
}
