///|
/// Compile an Access SQL query into `QueryIr` for the requested dialect.
/// MVP 1 compiles `SELECT` (to SQLite) and lowers `TRANSFORM ... PIVOT` to `CrosstabIr`.
/// Recognized non-SELECT action queries return `CompileStatus::Unsupported` instead of
/// guessing; `Postgres` refuses with `NotImplemented` until MVP 3.
pub fn compile(
  sql : String,
  name~ : String,
  dialect~ : @datasource.SqlDialect,
) -> @query.QueryIr raise @common.IrError {
  match dialect {
    Postgres =>
      raise @common.NotImplemented(feature="access_sql.postgres(\{name})")
    Sqlite => ()
  }
  let tokens = tokenize(sql)
  if tokens.length() == 0 || tokens[0].kind == Eof {
    raise @common.Invalid("access_sql: empty SQL for \{name}")
  }
  let p = Parser::new(sql, tokens)
  if p.is_kw("TRANSFORM") {
    let ct = p.parse_crosstab()
    ignore(
      p.peek().kind == Semi &&
      ({
        ignore(p.advance())
        true
      }),
    )
    let ctx = EmitCtx::new()
    match ct.select.from {
      Some(tr) => collect_table_deps(tr, ctx)
      None => ()
    }
    ctx.add_func(ct.aggregate)
    collect_expr_funcs(ct.pivot_expr, ctx)
    for item in ct.select.items {
      collect_expr_funcs(item.expr, ctx)
    }
    let row_headers = ct.select.items.map(fn(it) {
      @expr.ExprText::raw_only(it.raw_expr)
    })
    let crosstab : @query.CrosstabIr = {
      row_headers,
      column_header: @expr.ExprText::raw_only(ct.pivot_raw),
      value: @expr.ExprText::raw_only(ct.value_raw),
      aggregate: ct.aggregate,
      fixed_columns: ct.fixed_columns,
    }
    return {
      ir_version: @common.IR_VERSION,
      name,
      kind: Crosstab,
      raw_sql: sql,
      sqlite_sql: None,
      postgres_sql: None,
      params: ctx.params,
      dependencies: ctx.deps,
      functions_used: ctx.sorted_funcs(),
      crosstab: Some(crosstab),
      status: Pending,
    }
  }
  if p.is_kw("SELECT") {
    let stmt = p.parse_select()
    if p.peek().kind == Semi {
      ignore(p.advance())
    }
    if p.peek().kind != Eof {
      raise @common.Invalid("access_sql: trailing tokens in \{name}")
    }
    let ctx = EmitCtx::new()
    let sqlite_sql = emit_select_sqlite(stmt, ctx)
    return {
      ir_version: @common.IR_VERSION,
      name,
      kind: Select,
      raw_sql: sql,
      sqlite_sql: Some(sqlite_sql),
      postgres_sql: None,
      params: ctx.params,
      dependencies: ctx.deps,
      functions_used: ctx.sorted_funcs(),
      crosstab: None,
      status: Compiled,
    }
  }
  let (kind, feat) : (@query.QueryKind, String) = if p.is_kw("INSERT") {
    (Append, "sql.insert")
  } else if p.is_kw("UPDATE") {
    (Update, "sql.update")
  } else if p.is_kw("DELETE") {
    (Delete, "sql.delete")
  } else if p.is_kw("PARAMETERS") {
    (Select, "sql.parameters_clause")
  } else if p.is_kw("CREATE") || p.is_kw("ALTER") || p.is_kw("DROP") {
    (Ddl, "sql.ddl")
  } else {
    raise @common.NotSupported(feature="sql.statement(\{name})", at=None)
  }
  {
    ir_version: @common.IR_VERSION,
    name,
    kind,
    raw_sql: sql,
    sqlite_sql: None,
    postgres_sql: None,
    params: [],
    dependencies: [],
    functions_used: [],
    crosstab: None,
    status: Unsupported(features=[feat]),
  }
}
