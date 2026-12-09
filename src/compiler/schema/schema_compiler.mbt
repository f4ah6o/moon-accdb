///|
/// DAO FieldAttributeEnum.dbAutoIncrField = 16 (0x10) per Microsoft Learn.
const DAO_AUTO_INCR : Int32 = 16

///|
/// DAO RelationAttributeEnum per Microsoft Learn:
/// dbRelationDontEnforce = 2, dbRelationUpdateCascade = 256, dbRelationDeleteCascade = 4096.
const DAO_REL_DONT_ENFORCE : Int32 = 2

///|
const DAO_REL_UPDATE_CASCADE : Int32 = 256

///|
const DAO_REL_DELETE_CASCADE : Int32 = 4096

///|
/// Compile a `raw_dump/schema.json` document (schemas/raw/raw-schema.schema.json)
/// into the normalized `SchemaIr`.
pub fn compile_raw_schema(
  json_text : String,
) -> @schema.SchemaIr raise @common.IrError {
  let root = @json.parse(json_text) catch {
    e => raise @common.Invalid("raw schema JSON parse failed: \{e}")
  }
  let obj = expect_obj(root, "raw_schema")
  let raw_version = expect_int(obj, "raw_version", "raw_schema")
  if raw_version != 1 {
    raise @common.VersionMismatch(expected=1, actual=raw_version)
  }
  let raw_tables = expect_arr(obj, "tables", "raw_schema")
  let tables : Array[@schema.TableDef] = []
  for item in raw_tables {
    tables.push(compile_table(item))
  }
  let raw_rels = expect_arr(obj, "relations", "raw_schema")
  let relations : Array[@schema.RelationDef] = []
  for item in raw_rels {
    relations.push(compile_relation(item))
  }
  { ir_version: @common.IR_VERSION, tables, relations, }
}

///|
fn compile_table(j : Json) -> @schema.TableDef raise @common.IrError {
  let obj = expect_obj(j, "table")
  let name = expect_str(obj, "name", "table")
  let connect = opt_str(obj, "connect", "table.\{name}")
  let source_table = opt_str(obj, "source_table", "table.\{name}")
  let link : @schema.LinkInfo? = match (connect, source_table) {
    (Some(c), Some(st)) => Some({ connect: c, source_table: st, })
    (Some(c), None) => Some({ connect: c, source_table: name, })
    (None, _) => None
  }
  let columns : Array[@schema.ColumnDef] = []
  for item in expect_arr(obj, "columns", "table.\{name}") {
    columns.push(compile_column(item, name))
  }
  let indexes : Array[@schema.IndexDef] = []
  for item in expect_arr(obj, "indexes", "table.\{name}") {
    indexes.push(compile_index(item, name))
  }
  { name, columns, indexes, link, }
}

///|
fn compile_column(
  j : Json,
  table_name : String,
) -> @schema.ColumnDef raise @common.IrError {
  let ctx = "table.\{table_name}.column"
  let obj = expect_obj(j, ctx)
  let name = expect_str(obj, "name", ctx)
  let dao_type = expect_int(obj, "dao_type", "\{ctx}.\{name}")
  let size = opt_int(obj, "size", "\{ctx}.\{name}")
  let attrs = expect_int(obj, "attributes", "\{ctx}.\{name}")
  let required = expect_bool(obj, "required", "\{ctx}.\{name}")
  let allow_zero_length = expect_bool(
    obj,
    "allow_zero_length",
    "\{ctx}.\{name}",
  )
  let default_value = opt_str(obj, "default_value", "\{ctx}.\{name}").map(fn(
    s,
  ) {
    @expr.ExprText::raw_only(s)
  })
  let validation_rule = opt_str(obj, "validation_rule", "\{ctx}.\{name}").map(fn(
    s,
  ) {
    @expr.ExprText::raw_only(s)
  })
  let ordinal = expect_int(obj, "ordinal", "\{ctx}.\{name}")
  let (access_type, sqlite_type) = map_dao_type(dao_type, size, attrs)
  {
    name,
    access_type,
    sqlite_type,
    required,
    allow_zero_length,
    default_value,
    validation_rule,
    caption: None,
    description: None,
    ordinal,
    extra: {},
  }
}

///|
/// DAO DataTypeEnum codes per Microsoft Learn (`DataTypeEnum`).
fn map_dao_type(
  dao_type : Int32,
  size : Int32?,
  attrs : Int32,
) -> (@schema.AccessType, String) raise @common.IrError {
  match dao_type {
    1 => (YesNo, "INTEGER")
    2 => (Byte, "INTEGER")
    3 => (Integer, "INTEGER")
    4 =>
      if (attrs & DAO_AUTO_INCR) != 0 {
        (AutoNumber, "INTEGER PRIMARY KEY")
      } else {
        (Long, "INTEGER")
      }
    5 => (Currency, "INTEGER")
    6 => (Single, "REAL")
    7 => (Double, "REAL")
    8 => (DateTime, "TEXT")
    10 => (Text(size=size.unwrap_or(255)), "TEXT")
    11 => (OleObject, "BLOB")
    12 => (Memo, "TEXT")
    15 => (Guid, "TEXT")
    20 => (Decimal(precision=18, scale=0), "TEXT")
    101 => (Attachment, "BLOB")
    _ => raise @common.NotSupported(feature="dao_type(\{dao_type})", at=None)
  }
}

///|
fn compile_index(
  j : Json,
  table_name : String,
) -> @schema.IndexDef raise @common.IrError {
  let ctx = "table.\{table_name}.index"
  let obj = expect_obj(j, ctx)
  let name = expect_str(obj, "name", ctx)
  let primary = expect_bool(obj, "primary", ctx)
  let unique = expect_bool(obj, "unique", ctx)
  let columns : Array[@schema.IndexColumn] = []
  for f in expect_arr(obj, "fields", ctx) {
    match f {
      Array([String(col), True]) =>
        columns.push({ column: col, descending: true, })
      Array([String(col), False]) =>
        columns.push({ column: col, descending: false, })
      _ => raise @common.Invalid("\{ctx}.\{name}: invalid index field pair")
    }
  }
  { name, columns, primary, unique, }
}

///|
fn compile_relation(j : Json) -> @schema.RelationDef raise @common.IrError {
  let obj = expect_obj(j, "relation")
  let name = expect_str(obj, "name", "relation")
  let table = expect_str(obj, "table", "relation.\{name}")
  let foreign_table = expect_str(obj, "foreign_table", "relation.\{name}")
  let attrs = expect_int(obj, "attributes", "relation.\{name}")
  let fields : Array[@schema.FieldPair] = []
  for f in expect_arr(obj, "fields", "relation.\{name}") {
    match f {
      Array([String(field), String(foreign_field)]) =>
        fields.push({ field, foreign_field, })
      _ => raise @common.Invalid("relation.\{name}: invalid field pair")
    }
  }
  {
    name,
    table,
    foreign_table,
    fields,
    enforce: (attrs & DAO_REL_DONT_ENFORCE) == 0,
    cascade_update: (attrs & DAO_REL_UPDATE_CASCADE) != 0,
    cascade_delete: (attrs & DAO_REL_DELETE_CASCADE) != 0,
  }
}

///|
pub fn quote_sqlite_ident(name : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for c in name {
    if c == '"' {
      sb.write_string("\"\"")
    } else {
      sb.write_char(c)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
/// Generate SQLite DDL statements (`CREATE TABLE`, `CREATE INDEX`) for every local
/// (non-linked) table in `schema`. Linked tables are skipped because their data lives
/// in an external source unless explicitly merged.
pub fn to_sqlite_ddl(schema : @schema.SchemaIr) -> Array[String] {
  let stmts : Array[String] = []
  for table in schema.tables {
    if table.link is Some(_) {
      continue
    }
    let has_inline_pk = table.columns
      .iter()
      .any(fn(c) { c.access_type == AutoNumber })
    let parts : Array[String] = []
    for col in table.columns {
      let not_null = if col.required && col.access_type != AutoNumber {
        " NOT NULL"
      } else {
        ""
      }
      parts.push(
        "\{quote_sqlite_ident(col.name)} \{col.sqlite_type}\{not_null}",
      )
    }
    if !has_inline_pk {
      for idx in table.indexes {
        if idx.primary && idx.columns.length() > 0 {
          let cols = idx.columns
            .map(fn(ic) { quote_sqlite_ident(ic.column) })
            .join(", ")
          parts.push("PRIMARY KEY (\{cols})")
          break
        }
      }
    }
    let body = parts.join(", ")
    stmts.push("CREATE TABLE \{quote_sqlite_ident(table.name)} (\{body});")
    for idx in table.indexes {
      if idx.primary {
        continue
      }
      let uniq = if idx.unique { "UNIQUE " } else { "" }
      let cols = idx.columns
        .map(fn(ic) {
          let dir = if ic.descending { " DESC" } else { "" }
          "\{quote_sqlite_ident(ic.column)}\{dir}"
        })
        .join(", ")
      let idx_name = quote_sqlite_ident("\{table.name}_\{idx.name}")
      stmts.push(
        "CREATE \{uniq}INDEX \{idx_name} ON \{quote_sqlite_ident(table.name)} (\{cols});",
      )
    }
  }
  stmts
}

///|
/// Parse a decimal currency string (e.g. `"1200.0000"`, `"-45.5"`, `"0"`) into an exact
/// `Int64` scaled by 10^4 without passing through `Double`.
pub fn parse_currency_scaled(raw : String) -> Int64 raise @common.IrError {
  let s = raw.trim().to_string()
  if s.length() == 0 {
    raise @common.Invalid("empty currency string")
  }
  let chars = s.to_array()
  let mut i = 0
  let mut neg = false
  if chars[0] == '-' {
    neg = true
    i = 1
  } else if chars[0] == '+' {
    i = 1
  }
  if i >= chars.length() {
    raise @common.Invalid("invalid currency: \{raw}")
  }
  let mut whole = 0L
  let mut frac = 0L
  let mut frac_digits = 0
  let mut seen_dot = false
  let mut seen_digit = false
  while i < chars.length() {
    let c = chars[i]
    if c == '.' {
      if seen_dot {
        raise @common.Invalid("invalid currency (multiple dots): \{raw}")
      }
      seen_dot = true
    } else if c >= '0' && c <= '9' {
      seen_digit = true
      let d = (c.to_int() - 48).to_int64()
      if !seen_dot {
        whole = whole * 10L + d
      } else if frac_digits < 4 {
        frac = frac * 10L + d
        frac_digits = frac_digits + 1
      } else if d != 0L {
        raise @common.Invalid(
          "currency has more than 4 fractional digits: \{raw}",
        )
      }
    } else {
      raise @common.Invalid("invalid currency character in \{raw}")
    }
    i = i + 1
  }
  if !seen_digit {
    raise @common.Invalid("invalid currency: \{raw}")
  }
  while frac_digits < 4 {
    frac = frac * 10L
    frac_digits = frac_digits + 1
  }
  let mag = whole * 10000L + frac
  if neg {
    -mag
  } else {
    mag
  }
}

///|
/// Convert one `raw_dump/data/<table>.jsonl` JSON object into a parameterized SQLite
/// `INSERT` statement and its typed `Value` bindings.
pub fn jsonl_row_to_insert(
  table : @schema.TableDef,
  row_json : Json,
) -> (String, Array[@datasource.Value]) raise @common.IrError {
  let obj = expect_obj(row_json, "data_row.\{table.name}")
  let col_names : Array[String] = []
  let placeholders : Array[String] = []
  let values : Array[@datasource.Value] = []
  for col in table.columns {
    col_names.push(quote_sqlite_ident(col.name))
    placeholders.push("?")
    match obj.get(col.name) {
      None | Some(Null) => values.push(Null)
      Some(v) => values.push(convert_cell(col, v, table.name))
    }
  }
  let cols_s = col_names.join(", ")
  let ph_s = placeholders.join(", ")
  let sql = "INSERT INTO \{quote_sqlite_ident(table.name)} (\{cols_s}) VALUES (\{ph_s});"
  (sql, values)
}

///|
fn convert_cell(
  col : @schema.ColumnDef,
  v : Json,
  table_name : String,
) -> @datasource.Value raise @common.IrError {
  let ctx = "\{table_name}.\{col.name}"
  match col.access_type {
    Currency =>
      match v {
        String(s) => Currency(parse_currency_scaled(s))
        Number(n, ..) => Currency(parse_currency_scaled(n.to_string()))
        _ => raise @common.Invalid("\{ctx}: expected currency string or number")
      }
    YesNo =>
      match v {
        True => Bool(true)
        False => Bool(false)
        Number(n, ..) => Bool(n != 0.0)
        _ => raise @common.Invalid("\{ctx}: expected boolean")
      }
    AutoNumber | Byte | Integer | Long =>
      match v {
        Number(n, ..) => Int(n.to_int64())
        String(s) =>
          Int(
            @string.parse_int64(s) catch {
              _ => raise @common.Invalid("\{ctx}: bad integer \{s}")
            },
          )
        _ => raise @common.Invalid("\{ctx}: expected integer")
      }
    Single | Double =>
      match v {
        Number(n, ..) => Double(n)
        _ => raise @common.Invalid("\{ctx}: expected number")
      }
    DateTime =>
      match v {
        String(s) => Text(s)
        _ => raise @common.Invalid("\{ctx}: expected ISO-8601 date string")
      }
    Text(_) | Memo | Guid | Hyperlink | Decimal(_) =>
      match v {
        String(s) => Text(s)
        Number(n, ..) => Text(n.to_string())
        _ => raise @common.Invalid("\{ctx}: expected text")
      }
    _ =>
      raise @common.NotSupported(
        feature="cell_convert(\{col.sqlite_type})",
        at=None,
      )
  }
}

///|
fn expect_obj(
  j : Json,
  ctx : String,
) -> Map[String, Json] raise @common.IrError {
  match j {
    Object(m) => m
    _ => raise @common.Invalid("\{ctx}: expected JSON object")
  }
}

///|
fn expect_arr(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Array[Json] raise @common.IrError {
  match obj.get(key) {
    Some(Array(a)) => a
    _ => raise @common.Invalid("\{ctx}.\{key}: expected JSON array")
  }
}

///|
fn expect_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String raise @common.IrError {
  match obj.get(key) {
    Some(String(s)) => s
    _ => raise @common.Invalid("\{ctx}.\{key}: expected string")
  }
}

///|
fn opt_str(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> String? raise @common.IrError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise @common.Invalid("\{ctx}.\{key}: expected string or null")
  }
}

///|
fn expect_int(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Int32 raise @common.IrError {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => raise @common.Invalid("\{ctx}.\{key}: expected integer")
  }
}

///|
fn opt_int(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Int32? raise @common.IrError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) => Some(n.to_int())
    _ => raise @common.Invalid("\{ctx}.\{key}: expected integer or null")
  }
}

///|
fn expect_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Bool raise @common.IrError {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => raise @common.Invalid("\{ctx}.\{key}: expected boolean")
  }
}
