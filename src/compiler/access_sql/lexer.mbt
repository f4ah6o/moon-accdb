///|
#derive(Eq, Debug)
priv enum TokKind {
  Ident(String, Bool) // (name, was_bracketed)
  Str(String)
  DateLit(String)
  Num(String)
  Dot
  Bang
  Comma
  Semi
  LParen
  RParen
  Op(String)
  Eof
}

///|
priv struct Token {
  kind : TokKind
  start : Int32
  end : Int32
}

///|
fn tokenize(sql : String) -> Array[Token] raise @common.IrError {
  let chars = sql.to_array()
  let n = chars.length()
  let out : Array[Token] = []
  let mut i = 0
  while i < n {
    let c = chars[i]
    if is_ws(c) {
      i = i + 1
      continue
    }
    let start = i
    // Bracketed identifier `[...]`
    if c == '[' {
      let sb = StringBuilder()
      i = i + 1
      while i < n && chars[i] != ']' {
        sb.write_char(chars[i])
        i = i + 1
      }
      if i >= n {
        raise @common.Invalid("access_sql: unterminated '[' identifier")
      }
      i = i + 1
      out.push({ kind: Ident(sb.to_string(), true), start, end: i, })
      continue
    }
    // Date literal `#...#`
    if c == '#' {
      let sb = StringBuilder()
      i = i + 1
      while i < n && chars[i] != '#' {
        sb.write_char(chars[i])
        i = i + 1
      }
      if i >= n {
        raise @common.Invalid("access_sql: unterminated '#' date literal")
      }
      i = i + 1
      out.push({ kind: DateLit(sb.to_string()), start, end: i, })
      continue
    }
    // String literal `"..."` or `'...'` (Access SQL allows both, doubled quote escapes)
    if c == '"' || c == '\'' {
      let q = c
      let sb = StringBuilder()
      i = i + 1
      let mut closed = false
      while i < n {
        if chars[i] == q {
          if i + 1 < n && chars[i + 1] == q {
            sb.write_char(q)
            i = i + 2
          } else {
            i = i + 1
            closed = true
            break
          }
        } else {
          sb.write_char(chars[i])
          i = i + 1
        }
      }
      if !closed {
        raise @common.Invalid("access_sql: unterminated string literal")
      }
      out.push({ kind: Str(sb.to_string()), start, end: i, })
      continue
    }
    // Numbers
    if c >= '0' && c <= '9' {
      let sb = StringBuilder()
      while i < n && chars[i] >= '0' && chars[i] <= '9' {
        sb.write_char(chars[i])
        i = i + 1
      }
      if i < n && chars[i] == '.' {
        sb.write_char('.')
        i = i + 1
        while i < n && chars[i] >= '0' && chars[i] <= '9' {
          sb.write_char(chars[i])
          i = i + 1
        }
      }
      out.push({ kind: Num(sb.to_string()), start, end: i, })
      continue
    }
    // Single-char punctuation
    match c {
      '.' => {
        out.push({ kind: Dot, start, end: i + 1, })
        i = i + 1
        continue
      }
      '!' => {
        if i + 1 < n && chars[i + 1] == '=' {
          out.push({ kind: Op("!="), start, end: i + 2, })
          i = i + 2
        } else {
          out.push({ kind: Bang, start, end: i + 1, })
          i = i + 1
        }
        continue
      }
      ',' => {
        out.push({ kind: Comma, start, end: i + 1, })
        i = i + 1
        continue
      }
      ';' => {
        out.push({ kind: Semi, start, end: i + 1, })
        i = i + 1
        continue
      }
      '(' => {
        out.push({ kind: LParen, start, end: i + 1, })
        i = i + 1
        continue
      }
      ')' => {
        out.push({ kind: RParen, start, end: i + 1, })
        i = i + 1
        continue
      }
      '<' => {
        if i + 1 < n && chars[i + 1] == '=' {
          out.push({ kind: Op("<="), start, end: i + 2, })
          i = i + 2
        } else if i + 1 < n && chars[i + 1] == '>' {
          out.push({ kind: Op("<>"), start, end: i + 2, })
          i = i + 2
        } else {
          out.push({ kind: Op("<"), start, end: i + 1, })
          i = i + 1
        }
        continue
      }
      '>' => {
        if i + 1 < n && chars[i + 1] == '=' {
          out.push({ kind: Op(">="), start, end: i + 2, })
          i = i + 2
        } else {
          out.push({ kind: Op(">"), start, end: i + 1, })
          i = i + 1
        }
        continue
      }
      '=' | '+' | '-' | '*' | '/' | '\\' | '&' => {
        out.push({ kind: Op(c.to_string()), start, end: i + 1, })
        i = i + 1
        continue
      }
      _ => ()
    }
    // Identifier (ASCII letters, `_`, or non-ASCII such as Japanese)
    if is_ident_start(c) {
      let sb = StringBuilder()
      while i < n && is_ident_part(chars[i]) {
        sb.write_char(chars[i])
        i = i + 1
      }
      out.push({ kind: Ident(sb.to_string(), false), start, end: i, })
      continue
    }
    raise @common.Invalid("access_sql: unexpected character '\{c}'")
  }
  out.push({ kind: Eof, start: n, end: n, })
  out
}

///|
fn is_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

///|
fn is_ident_start(c : Char) -> Bool {
  let code = c.to_int()
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || code >= 0x80
}

///|
fn is_ident_part(c : Char) -> Bool {
  is_ident_start(c) || (c >= '0' && c <= '9')
}

///|
fn ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if c >= 'a' && c <= 'z' {
      sb.write_char(Int32::unsafe_to_char(c.to_int() - 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}
