///|
priv struct Parser {
  sql_chars : Array[Char]
  tokens : Array[Token]
  mut pos : Int32
}

///|
fn Parser::new(sql : String, tokens : Array[Token]) -> Parser {
  { sql_chars: sql.to_array(), tokens, pos: 0, }
}

///|
fn Parser::peek(self : Parser) -> Token {
  self.tokens[self.pos]
}

///|
fn Parser::advance(self : Parser) -> Token {
  let t = self.tokens[self.pos]
  if self.pos + 1 < self.tokens.length() {
    self.pos = self.pos + 1
  }
  t
}

///|
fn Parser::is_kw(self : Parser, kw : String) -> Bool {
  match self.peek().kind {
    Ident(s, false) => ascii_upper(s) == kw
    _ => false
  }
}

///|
fn Parser::eat_kw(self : Parser, kw : String) -> Bool {
  if self.is_kw(kw) {
    ignore(self.advance())
    true
  } else {
    false
  }
}

///|
fn Parser::expect_kw(self : Parser, kw : String) -> Unit raise @common.IrError {
  if !self.eat_kw(kw) {
    raise @common.Invalid("access_sql: expected keyword \{kw}")
  }
}

///|
fn Parser::slice_raw(self : Parser, start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  for i = start; i < end && i < self.sql_chars.length(); i = i + 1 {
    sb.write_char(self.sql_chars[i])
  }
  sb.to_string().trim().to_string()
}

///|
fn Parser::parse_select(self : Parser) -> SelectStmt raise @common.IrError {
  self.expect_kw("SELECT")
  let distinct = self.eat_kw("DISTINCT")
  let mut top : Int32? = None
  if self.eat_kw("TOP") {
    match self.advance().kind {
      Num(s) => {
        let n = @string.parse_int(s) catch {
          _ => raise @common.Invalid("access_sql: invalid TOP count \{s}")
        }
        if self.eat_kw("PERCENT") {
          raise @common.NotSupported(feature="sql.top_percent", at=None)
        }
        top = Some(n)
      }
      _ => raise @common.Invalid("access_sql: expected integer after TOP")
    }
  }
  let items : Array[SelectItem] = []
  while true {
    let start = self.peek().start
    let expr = self.parse_expr()
    let end = self.tokens[self.pos - 1].end
    let raw_expr = self.slice_raw(start, end)
    let mut alias_name : String? = None
    if self.eat_kw("AS") {
      alias_name = Some(self.expect_ident())
    }
    items.push({ expr, alias_name, raw_expr, })
    if self.peek().kind == Comma {
      ignore(self.advance())
    } else {
      break
    }
  }
  let from : TableRef? = if self.eat_kw("FROM") {
    Some(self.parse_table_ref())
  } else {
    None
  }
  let where_clause : SqlExpr? = if self.eat_kw("WHERE") {
    Some(self.parse_expr())
  } else {
    None
  }
  let group_by : Array[SqlExpr] = []
  if self.eat_kw("GROUP") {
    self.expect_kw("BY")
    while true {
      group_by.push(self.parse_expr())
      if self.peek().kind == Comma {
        ignore(self.advance())
      } else {
        break
      }
    }
  }
  let having : SqlExpr? = if self.eat_kw("HAVING") {
    Some(self.parse_expr())
  } else {
    None
  }
  let order_by : Array[OrderItem] = []
  if self.eat_kw("ORDER") {
    self.expect_kw("BY")
    while true {
      let e = self.parse_expr()
      let desc = if self.eat_kw("DESC") {
        true
      } else {
        ignore(self.eat_kw("ASC"))
        false
      }
      order_by.push({ expr: e, desc, })
      if self.peek().kind == Comma {
        ignore(self.advance())
      } else {
        break
      }
    }
  }
  if self.is_kw("UNION") {
    raise @common.NotSupported(feature="sql.union", at=None)
  }
  { distinct, top, items, from, where_clause, group_by, having, order_by, }
}

///|
fn Parser::parse_crosstab(self : Parser) -> CrosstabStmt raise @common.IrError {
  self.expect_kw("TRANSFORM")
  let agg = self.expect_ident()
  if self.peek().kind != LParen {
    raise @common.Invalid("access_sql: expected '(' after TRANSFORM aggregate")
  }
  ignore(self.advance())
  let val_start = self.peek().start
  ignore(self.parse_expr())
  let val_end = self.tokens[self.pos - 1].end
  let value_raw = self.slice_raw(val_start, val_end)
  if self.peek().kind != RParen {
    raise @common.Invalid("access_sql: expected ')' in TRANSFORM")
  }
  ignore(self.advance())
  if self.eat_kw("AS") {
    ignore(self.expect_ident())
  }
  let select = self.parse_select()
  self.expect_kw("PIVOT")
  let p_start = self.peek().start
  let pivot_expr = self.parse_expr()
  let p_end = self.tokens[self.pos - 1].end
  let pivot_raw = self.slice_raw(p_start, p_end)
  let mut fixed_columns : Array[String]? = None
  if self.eat_kw("IN") {
    if self.peek().kind != LParen {
      raise @common.Invalid("access_sql: expected '(' after PIVOT ... IN")
    }
    ignore(self.advance())
    let cols : Array[String] = []
    while true {
      match self.advance().kind {
        Str(s) | Num(s) | Ident(s, _) => cols.push(s)
        _ => raise @common.Invalid("access_sql: invalid PIVOT IN value")
      }
      if self.peek().kind == Comma {
        ignore(self.advance())
      } else {
        break
      }
    }
    if self.peek().kind != RParen {
      raise @common.Invalid("access_sql: expected ')' after PIVOT IN")
    }
    ignore(self.advance())
    fixed_columns = Some(cols)
  }
  { aggregate: agg, value_raw, select, pivot_expr, pivot_raw, fixed_columns, }
}

///|
fn Parser::parse_table_ref(self : Parser) -> TableRef raise @common.IrError {
  let mut left : TableRef = if self.peek().kind == LParen {
    ignore(self.advance())
    let inner = self.parse_table_ref()
    if self.peek().kind != RParen {
      raise @common.Invalid("access_sql: expected ')' in FROM clause")
    }
    ignore(self.advance())
    Paren(inner)
  } else {
    let name = self.expect_ident()
    let alias_name : String? = if self.eat_kw("AS") {
      Some(self.expect_ident())
    } else if self.is_alias_ident() {
      Some(self.expect_ident())
    } else {
      None
    }
    Table(name, alias_name)
  }
  while true {
    let kind : JoinKind? = if self.eat_kw("INNER") {
      self.expect_kw("JOIN")
      Some(Inner)
    } else if self.eat_kw("LEFT") {
      ignore(self.eat_kw("OUTER"))
      self.expect_kw("JOIN")
      Some(Left)
    } else if self.eat_kw("RIGHT") {
      ignore(self.eat_kw("OUTER"))
      self.expect_kw("JOIN")
      Some(Right)
    } else if self.eat_kw("JOIN") {
      Some(Inner)
    } else {
      None
    }
    match kind {
      None => break
      Some(jk) => {
        let right = self.parse_table_atom()
        self.expect_kw("ON")
        let on_expr = self.parse_expr()
        left = Join(jk, left, right, on_expr)
      }
    }
  }
  left
}

///|
fn Parser::parse_table_atom(self : Parser) -> TableRef raise @common.IrError {
  if self.peek().kind == LParen {
    ignore(self.advance())
    let inner = self.parse_table_ref()
    if self.peek().kind != RParen {
      raise @common.Invalid("access_sql: expected ')' in JOIN")
    }
    ignore(self.advance())
    Paren(inner)
  } else {
    let name = self.expect_ident()
    let alias_name : String? = if self.eat_kw("AS") {
      Some(self.expect_ident())
    } else if self.is_alias_ident() {
      Some(self.expect_ident())
    } else {
      None
    }
    Table(name, alias_name)
  }
}

///|
fn Parser::is_alias_ident(self : Parser) -> Bool {
  match self.peek().kind {
    Ident(s, false) => {
      let u = ascii_upper(s)
      !(u == "INNER" ||
      u == "LEFT" ||
      u == "RIGHT" ||
      u == "OUTER" ||
      u == "JOIN" ||
      u == "ON" ||
      u == "WHERE" ||
      u == "GROUP" ||
      u == "HAVING" ||
      u == "ORDER" ||
      u == "PIVOT" ||
      u == "UNION")
    }
    Ident(_, true) => true
    _ => false
  }
}

///|
fn Parser::expect_ident(self : Parser) -> String raise @common.IrError {
  match self.advance().kind {
    Ident(s, _) => s
    _ => raise @common.Invalid("access_sql: expected identifier")
  }
}

///|
fn Parser::parse_expr(self : Parser) -> SqlExpr raise @common.IrError {
  self.parse_or()
}

///|
fn Parser::parse_or(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_and()
  while self.eat_kw("OR") {
    let right = self.parse_and()
    left = Binary("OR", left, right)
  }
  left
}

///|
fn Parser::parse_and(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_not()
  while self.eat_kw("AND") {
    let right = self.parse_not()
    left = Binary("AND", left, right)
  }
  left
}

///|
fn Parser::parse_not(self : Parser) -> SqlExpr raise @common.IrError {
  if self.eat_kw("NOT") {
    Unary("NOT", self.parse_not())
  } else {
    self.parse_cmp()
  }
}

///|
fn Parser::parse_cmp(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_concat()
  while true {
    if self.eat_kw("IS") {
      let neg = self.eat_kw("NOT")
      self.expect_kw("NULL")
      left = IsNull(left, neg)
      continue
    }
    let neg_prefix = if self.is_kw("NOT") {
      // Peek ahead for NOT IN / NOT BETWEEN / NOT LIKE
      let saved = self.pos
      ignore(self.advance())
      if self.is_kw("IN") || self.is_kw("BETWEEN") || self.is_kw("LIKE") {
        true
      } else {
        self.pos = saved
        false
      }
    } else {
      false
    }
    if self.eat_kw("BETWEEN") {
      let lo = self.parse_concat()
      self.expect_kw("AND")
      let hi = self.parse_concat()
      left = Between(left, lo, hi, neg_prefix)
      continue
    }
    if self.eat_kw("IN") {
      if self.peek().kind != LParen {
        raise @common.Invalid("access_sql: expected '(' after IN")
      }
      ignore(self.advance())
      let vals : Array[SqlExpr] = []
      while true {
        vals.push(self.parse_expr())
        if self.peek().kind == Comma {
          ignore(self.advance())
        } else {
          break
        }
      }
      if self.peek().kind != RParen {
        raise @common.Invalid("access_sql: expected ')' after IN list")
      }
      ignore(self.advance())
      left = InList(left, vals, neg_prefix)
      continue
    }
    if self.eat_kw("LIKE") {
      let right = self.parse_concat()
      let op = if neg_prefix { "NOT LIKE" } else { "LIKE" }
      left = Binary(op, left, right)
      continue
    }
    match self.peek().kind {
      Op(op) if op == "=" ||
        op == "<>" ||
        op == "!=" ||
        op == "<" ||
        op == "<=" ||
        op == ">" ||
        op == ">=" => {
        ignore(self.advance())
        let right = self.parse_concat()
        left = Binary(op, left, right)
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::parse_concat(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_add()
  while self.peek().kind == Op("&") {
    ignore(self.advance())
    let right = self.parse_add()
    left = Binary("&", left, right)
  }
  left
}

///|
fn Parser::parse_add(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_mul()
  while true {
    match self.peek().kind {
      Op("+") | Op("-") => {
        let op = match self.advance().kind {
          Op(s) => s
          _ => "+"
        }
        let right = self.parse_mul()
        left = Binary(op, left, right)
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::parse_mul(self : Parser) -> SqlExpr raise @common.IrError {
  let mut left = self.parse_unary()
  while true {
    match self.peek().kind {
      Op("*") | Op("/") | Op("\\") => {
        let op = match self.advance().kind {
          Op(s) => s
          _ => "*"
        }
        let right = self.parse_unary()
        left = Binary(op, left, right)
      }
      _ if self.eat_kw("MOD") => {
        let right = self.parse_unary()
        left = Binary("MOD", left, right)
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::parse_unary(self : Parser) -> SqlExpr raise @common.IrError {
  match self.peek().kind {
    Op("-") => {
      ignore(self.advance())
      Unary("-", self.parse_unary())
    }
    Op("+") => {
      ignore(self.advance())
      self.parse_unary()
    }
    _ => self.parse_primary()
  }
}

///|
fn Parser::parse_primary(self : Parser) -> SqlExpr raise @common.IrError {
  match self.peek().kind {
    Op("*") => {
      ignore(self.advance())
      Star(None)
    }
    Str(s) => {
      ignore(self.advance())
      LitStr(s)
    }
    DateLit(s) => {
      ignore(self.advance())
      LitDate(s)
    }
    Num(s) => {
      ignore(self.advance())
      LitNum(s)
    }
    LParen => {
      ignore(self.advance())
      let e = self.parse_expr()
      if self.peek().kind != RParen {
        raise @common.Invalid("access_sql: expected ')'")
      }
      ignore(self.advance())
      Paren(e)
    }
    Ident(s, false) if ascii_upper(s) == "NULL" => {
      ignore(self.advance())
      LitNull
    }
    Ident(s, false) if ascii_upper(s) == "TRUE" => {
      ignore(self.advance())
      LitBool(true)
    }
    Ident(s, false) if ascii_upper(s) == "FALSE" => {
      ignore(self.advance())
      LitBool(false)
    }
    Ident(first, _) => {
      ignore(self.advance())
      // Function call: `Name(...)`
      if self.peek().kind == LParen {
        ignore(self.advance())
        let args : Array[SqlExpr] = []
        if self.peek().kind != RParen {
          while true {
            args.push(self.parse_expr())
            if self.peek().kind == Comma {
              ignore(self.advance())
            } else {
              break
            }
          }
        }
        if self.peek().kind != RParen {
          raise @common.Invalid("access_sql: expected ')' in call \{first}")
        }
        ignore(self.advance())
        return Call(first, args)
      }
      // Bang reference: `[Forms]![F_検索]![txt開始日]`
      if self.peek().kind == Bang {
        let path : Array[String] = [first]
        while self.peek().kind == Bang {
          ignore(self.advance())
          path.push(self.expect_ident())
        }
        return BangRef(path)
      }
      // Dotted reference: `T.C` or `T.*`
      if self.peek().kind == Dot {
        let parts : Array[String] = [first]
        while self.peek().kind == Dot {
          ignore(self.advance())
          if self.peek().kind == Op("*") {
            ignore(self.advance())
            return Star(Some(parts.join(".")))
          }
          parts.push(self.expect_ident())
        }
        return ColRef(parts)
      }
      ColRef([first])
    }
    _ => raise @common.Invalid("access_sql: unexpected token in expression")
  }
}
