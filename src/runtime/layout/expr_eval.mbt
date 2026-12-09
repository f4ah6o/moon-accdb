///|
/// Evaluation context for a report control's `ControlSource`.
priv struct EvalEnv {
  row : Map[String, @datasource.Value]
  page : Int32
  pages : Int32
}

///|
/// Evaluate a control's `ControlSource` expression (MVP 1 subset):
/// - Plain column name (`受注ID` or `[商品名]`)
/// - `=` expression with `[Page]`, `[Pages]`, `[Column]`, string literals `"..."`,
///   numeric literals, and `&` concatenation (Access treats NULL as `""`).
/// Any function call (e.g. `=税込([金額])`, `=Sum([金額])`) refuses explicitly with
/// `NotImplemented(feature="expr.call(<name>)")` until MVP 2.
fn eval_control_source(
  raw : String,
  env : EvalEnv,
) -> @datasource.Value raise @common.IrError {
  let trimmed = raw.trim().to_string()
  if trimmed.length() == 0 {
    return Null
  }
  if !trimmed.has_prefix("=") {
    let col = strip_brackets(trimmed)
    return lookup_field(env, col)
  }
  let body = trimmed[1:].to_string().trim().to_string()
  eval_formula(body, env)
}

///|
fn strip_brackets(s : String) -> String {
  if s.has_prefix("[") && s.has_suffix("]") && s.length() >= 2 {
    s[1:s.length() - 1].to_string()
  } else {
    s
  }
}

///|
fn lookup_field(
  env : EvalEnv,
  name : String,
) -> @datasource.Value raise @common.IrError {
  let u = ascii_upper(name)
  if u == "PAGE" {
    return Int(env.page.to_int64())
  }
  if u == "PAGES" {
    return Int(env.pages.to_int64())
  }
  match env.row.get(name) {
    Some(v) => v
    None =>
      // Access column lookup is case-insensitive.
      match env.row.get(u) {
        Some(v) => v
        None => raise @common.Invalid("layout: unknown field [\{name}]")
      }
  }
}

///|
/// Minimal formula evaluator for MVP 1: supports `&` concatenation of atoms
/// (`[Ident]`, `Ident`, `"..."`, `'...'`, numbers), and explicitly detects function
/// calls `Name(...)` to refuse them by name (`NotImplemented(feature="expr.call(Name)")`).
fn eval_formula(
  expr : String,
  env : EvalEnv,
) -> @datasource.Value raise @common.IrError {
  let parts = split_top_level_amp(expr)
  if parts.length() == 1 {
    return eval_atom(parts[0], env)
  }
  let sb = StringBuilder()
  for p in parts {
    let v = eval_atom(p, env)
    // Access `&` coerces NULL to empty string.
    sb.write_string(format_value(v, None))
  }
  Text(sb.to_string())
}

///|
fn eval_atom(
  raw : String,
  env : EvalEnv,
) -> @datasource.Value raise @common.IrError {
  let s = raw.trim().to_string()
  if s.length() == 0 {
    return Null
  }
  // Quoted string literal
  if (s.has_prefix("\"") && s.has_suffix("\"") && s.length() >= 2) ||
    (s.has_prefix("'") && s.has_suffix("'") && s.length() >= 2) {
    let q = s.to_array()[0]
    let inner = s[1:s.length() - 1].to_string()
    return Text(unescape_doubled(inner, q))
  }
  // Bracketed identifier `[Page]`, `[商品名]`
  if s.has_prefix("[") && s.has_suffix("]") && s.length() >= 2 {
    return lookup_field(env, s[1:s.length() - 1].to_string())
  }
  // Detect function call `FuncName(...)` so we refuse by exact function name.
  match find_call_name(s) {
    Some(fn_name) =>
      raise @common.NotImplemented(feature="expr.call(\{fn_name})")
    None => ()
  }
  // Check for unsupported arithmetic/comparison operators in MVP 1
  if contains_unsupported_op(s) {
    raise @common.NotImplemented(feature="expr.formula(\{s})")
  }
  // Plain identifier
  lookup_field(env, s)
}

///|
fn find_call_name(s : String) -> String? {
  let chars = s.to_array()
  let mut lp = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '(' {
      lp = i
      break
    }
  }
  if lp > 0 && chars[chars.length() - 1] == ')' {
    let name = s[:lp].to_string().trim().to_string()
    if name.length() > 0 && !name.contains(" ") {
      return Some(name)
    }
  }
  None
}

///|
fn contains_unsupported_op(s : String) -> Bool {
  for c in s {
    if c == '+' ||
      c == '-' ||
      c == '*' ||
      c == '/' ||
      c == '=' ||
      c == '<' ||
      c == '>' {
      return true
    }
  }
  false
}

///|
fn split_top_level_amp(s : String) -> Array[String] raise @common.IrError {
  let out : Array[String] = []
  let sb = StringBuilder()
  let chars = s.to_array()
  let mut i = 0
  let mut depth = 0
  let mut in_bracket = false
  let mut quote : Char? = None
  while i < chars.length() {
    let c = chars[i]
    match quote {
      Some(q) => {
        sb.write_char(c)
        if c == q {
          if i + 1 < chars.length() && chars[i + 1] == q {
            sb.write_char(q)
            i = i + 2
            continue
          } else {
            quote = None
          }
        }
      }
      None =>
        if in_bracket {
          sb.write_char(c)
          if c == ']' {
            in_bracket = false
          }
        } else if c == '"' || c == '\'' {
          quote = Some(c)
          sb.write_char(c)
        } else if c == '[' {
          in_bracket = true
          sb.write_char(c)
        } else if c == '(' {
          depth = depth + 1
          sb.write_char(c)
        } else if c == ')' {
          depth = depth - 1
          sb.write_char(c)
        } else if c == '&' && depth == 0 {
          out.push(sb.to_string())
          sb.reset()
        } else {
          sb.write_char(c)
        }
    }
    i = i + 1
  }
  if quote is Some(_) || in_bracket || depth != 0 {
    raise @common.Invalid("layout: malformed expression: \{s}")
  }
  out.push(sb.to_string())
  out
}

///|
fn unescape_doubled(s : String, q : Char) -> String {
  let sb = StringBuilder()
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == q && i + 1 < chars.length() && chars[i + 1] == q {
      sb.write_char(q)
      i = i + 2
    } else {
      sb.write_char(chars[i])
      i = i + 1
    }
  }
  sb.to_string()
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
