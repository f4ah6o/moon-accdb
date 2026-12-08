///|
/// `accdbc validate <file>`: decode an IR file and re-encode it (exit 1 if it is not a
/// valid IR). The only subcommand Phase 0 implements; the compilers are stubs.
async fn main {
  let args = @env.args()
  match args {
    [_, "version"] => println("accdbc 0.0.1 (phase 0: IR only)")
    [_, "validate", path] =>
      try {
        let text = @fs.read_text(path)
        ignore(@validate.roundtrip(path, text))
        println("ok: \{path}")
      } catch {
        e => {
          eprintln("accdbc: \{path}: \{@validate.describe_error(e)}")
          @env.exit(1)
        }
      }
    _ => {
      eprintln("usage: accdbc version | validate <ir.json>")
      @env.exit(2)
    }
  }
}
