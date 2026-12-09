///|
priv struct EmitCtx {
  params : Array[@query.QueryParam]
  param_index : Map[String, String]
  deps : Array[@common.ObjectRef]
  dep_seen : Map[String, Bool]
  funcs : Map[String, Bool]
}

///|
fn EmitCtx::new() -> EmitCtx {
  { params: [], param_index: {}, deps: [], dep_seen: {}, funcs: {}, }
}

///|
fn EmitCtx::add_dep(
  self : EmitCtx,
  kind : @common.ObjectKind,
  name : String,
) -> Unit {
  let tag = match kind {
    Table => "Table"
    Query => "Query"
    Form => "Form"
    Report => "Report"
    Module => "Module"
    Macro => "Macro"
  }
  let k = "\{tag}:\{name}"
  if !self.dep_seen.contains(k) {
    self.dep_seen[k] = true
    self.deps.push({ kind, name, })
  }
}

///|
fn EmitCtx::add_func(self : EmitCtx, name : String) -> Unit {
  self.funcs[name] = true
}

///|
fn EmitCtx::bind_form_ref(self : EmitCtx, path : Array[String]) -> String {
  let key = path.join("!")
  match self.param_index.get(key) {
    Some(ph) => ph
    None => {
      let idx = self.params.length()
      let name = "param_\{idx}"
      let placeholder = ":\{name}"
      self.param_index[key] = placeholder
      self.params.push({
        name,
        placeholder,
        source: FormRef(path~),
        access_type: None,
      })
      if path.length() >= 2 && ascii_upper(path[0]) == "FORMS" {
        self.add_dep(Form, path[1])
      }
      placeholder
    }
  }
}

///|
fn EmitCtx::sorted_funcs(self : EmitCtx) -> Array[String] {
  let out : Array[String] = []
  for k, _ in self.funcs {
    out.push(k)
  }
  out.sort_by(fn(a, b) { a.lexical_compare(b) })
  out
}

///|
fn quote_ident(name : String) -> String {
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
fn quote_sql_str(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('\'')
  for c in s {
    if c == '\'' {
      sb.write_string("''")
    } else {
      sb.write_char(c)
    }
  }
  sb.write_char('\'')
  sb.to_string()
}

///|
/// Normalize Access `#date#` literal to ISO-8601 `'YYYY-MM-DD'`.
/// Accepts `#YYYY/MM/DD#`, `#YYYY-MM-DD#`, and US `#MM/DD/YYYY#` (with 4-digit year).
/// Two-digit years are ambiguous and refused explicitly.
fn normalize_access_date(raw : String) -> String raise @common.IrError {
  let s = raw.trim().to_string()
  let sep = if s.contains("/") {
    '/'
  } else if s.contains("-") {
    '-'
  } else {
    raise @common.NotSupported(feature="sql.date_literal(\{raw})", at=None)
  }
  let parts : Array[String] = []
  let sb = StringBuilder()
  for c in s {
    if c == sep {
      parts.push(sb.to_string())
      sb.reset()
    } else {
      sb.write_char(c)
    }
  }
  parts.push(sb.to_string())
  if parts.length() != 3 {
    raise @common.NotSupported(feature="sql.date_literal(\{raw})", at=None)
  }
  let (y, m, d) = if parts[0].length() == 4 {
    (parts[0], parts[1], parts[2])
  } else if parts[2].length() == 4 {
    (parts[2], parts[0], parts[1])
  } else {
    raise @common.NotSupported(feature="sql.date_2digit_year(\{raw})", at=None)
  }
  let pad2 = fn(x : String) -> String {
    if x.length() == 1 {
      "0\{x}"
    } else {
      x
    }
  }
  "\{y}-\{pad2(m)}-\{pad2(d)}"
}

///|
fn emit_select_sqlite(
  stmt : SelectStmt,
  ctx : EmitCtx,
) -> String raise @common.IrError {
  // Collect table dependencies first from FROM before expressions so table deps precede form deps.
  let from_sql : String? = match stmt.from {
    Some(tr) => Some(emit_table_ref(tr, ctx))
    None => None
  }
  let parts : Array[String] = []
  let mut head = "SELECT"
  if stmt.distinct {
    head = "\{head} DISTINCT"
  }
  let item_sqls : Array[String] = []
  for item in stmt.items {
    let e_sql = emit_expr(item.expr, ctx)
    match item.alias_name {
      Some(a) => item_sqls.push("\{e_sql} AS \{quote_ident(a)}")
      None => item_sqls.push(e_sql)
    }
  }
  let items_joined = item_sqls.join(", ")
  parts.push("\{head} \{items_joined}")
  match from_sql {
    Some(f) => parts.push("FROM \{f}")
    None => ()
  }
  match stmt.where_clause {
    Some(w) => parts.push("WHERE \{emit_expr(w, ctx)}")
    None => ()
  }
  if stmt.group_by.length() > 0 {
    let g_sqls : Array[String] = []
    for g in stmt.group_by {
      g_sqls.push(emit_expr(g, ctx))
    }
    let g_joined = g_sqls.join(", ")
    parts.push("GROUP BY \{g_joined}")
  }
  match stmt.having {
    Some(h) => parts.push("HAVING \{emit_expr(h, ctx)}")
    None => ()
  }
  if stmt.order_by.length() > 0 {
    let o_sqls : Array[String] = []
    for o in stmt.order_by {
      let e_sql = emit_expr(o.expr, ctx)
      if o.desc {
        o_sqls.push("\{e_sql} DESC")
      } else {
        o_sqls.push(e_sql)
      }
    }
    let o_joined = o_sqls.join(", ")
    parts.push("ORDER BY \{o_joined}")
  }
  match stmt.top {
    Some(n) => parts.push("LIMIT \{n}")
    None => ()
  }
  parts.join(" ")
}

///|
fn emit_table_ref(tr : TableRef, ctx : EmitCtx) -> String raise @common.IrError {
  match tr {
    Table(name, alias_name) => {
      ctx.add_dep(Table, name)
      let q = quote_ident(name)
      match alias_name {
        Some(a) => "\{q} AS \{quote_ident(a)}"
        None => q
      }
    }
    Paren(inner) => "(\{emit_table_ref(inner, ctx)})"
    Join(kind, left, right, on_expr) => {
      let l = emit_table_ref(left, ctx)
      let r = emit_table_ref(right, ctx)
      let kw = match kind {
        Inner => "INNER JOIN"
        Left => "LEFT JOIN"
        Right => "RIGHT JOIN"
      }
      let on_s = emit_expr(on_expr, ctx)
      "\{l} \{kw} \{r} ON \{on_s}"
    }
  }
}

///|
fn emit_expr(expr : SqlExpr, ctx : EmitCtx) -> String raise @common.IrError {
  match expr {
    LitStr(s) => quote_sql_str(s)
    LitDate(d) => quote_sql_str(normalize_access_date(d))
    LitNum(n) => n
    LitBool(true) => "1"
    LitBool(false) => "0"
    LitNull => "NULL"
    Star(None) => "*"
    Star(Some(t)) => "\{quote_ident(t)}.*"
    ColRef(parts) => parts.map(quote_ident).join(".")
    BangRef(path) => ctx.bind_form_ref(path)
    Paren(inner) => "(\{emit_expr(inner, ctx)})"
    Unary(op, inner) =>
      if op == "NOT" {
        "NOT \{emit_expr(inner, ctx)}"
      } else {
        "\{op}\{emit_expr(inner, ctx)}"
      }
    IsNull(inner, neg) => {
      let e = emit_expr(inner, ctx)
      if neg {
        "\{e} IS NOT NULL"
      } else {
        "\{e} IS NULL"
      }
    }
    Between(target, lo, hi, neg) => {
      let t = emit_expr(target, ctx)
      let l = emit_expr(lo, ctx)
      let h = emit_expr(hi, ctx)
      let kw = if neg { "NOT BETWEEN" } else { "BETWEEN" }
      "\{t} \{kw} \{l} AND \{h}"
    }
    InList(target, vals, neg) => {
      let t = emit_expr(target, ctx)
      let vs : Array[String] = []
      for v in vals {
        vs.push(emit_expr(v, ctx))
      }
      let kw = if neg { "NOT IN" } else { "IN" }
      let joined = vs.join(", ")
      "\{t} \{kw} (\{joined})"
    }
    Binary(op, lhs, rhs) => {
      let l = emit_expr(lhs, ctx)
      let r = emit_expr(rhs, ctx)
      if op == "&" {
        // Access `&` coerces NULL to empty string; SQLite `||` propagates NULL.
        "COALESCE(\{l}, '') || COALESCE(\{r}, '')"
      } else if op == "MOD" {
        "(\{l} % \{r})"
      } else if op == "\\" {
        "(CAST(\{l} AS INTEGER) / CAST(\{r} AS INTEGER))"
      } else {
        "\{l} \{op} \{r}"
      }
    }
    Call(name, args) => {
      let u = ascii_upper(name)
      if u == "IIF" && args.length() == 3 {
        let c = emit_expr(args[0], ctx)
        let t = emit_expr(args[1], ctx)
        let f = emit_expr(args[2], ctx)
        return "CASE WHEN \{c} THEN \{t} ELSE \{f} END"
      }
      ctx.add_func(name)
      let arg_sqls : Array[String] = []
      for a in args {
        arg_sqls.push(emit_expr(a, ctx))
      }
      let joined = arg_sqls.join(", ")
      "\{name}(\{joined})"
    }
  }
}

///|
fn collect_expr_funcs(expr : SqlExpr, ctx : EmitCtx) -> Unit {
  match expr {
    Call(name, args) => {
      if ascii_upper(name) != "IIF" {
        ctx.add_func(name)
      }
      for a in args {
        collect_expr_funcs(a, ctx)
      }
    }
    Unary(_, e) | Paren(e) | IsNull(e, _) => collect_expr_funcs(e, ctx)
    Binary(_, l, r) => {
      collect_expr_funcs(l, ctx)
      collect_expr_funcs(r, ctx)
    }
    Between(a, b, c, _) => {
      collect_expr_funcs(a, ctx)
      collect_expr_funcs(b, ctx)
      collect_expr_funcs(c, ctx)
    }
    InList(a, xs, _) => {
      collect_expr_funcs(a, ctx)
      for x in xs {
        collect_expr_funcs(x, ctx)
      }
    }
    _ => ()
  }
}

///|
fn collect_table_deps(tr : TableRef, ctx : EmitCtx) -> Unit {
  match tr {
    Table(name, _) => ctx.add_dep(Table, name)
    Paren(inner) => collect_table_deps(inner, ctx)
    Join(_, l, r, _) => {
      collect_table_deps(l, ctx)
      collect_table_deps(r, ctx)
    }
  }
}
