# Agent guide

Compiler and browser runtime that takes a legacy Access (`.accdb`) to the browser first, then lets
the data move to an external DB or low-code. The IR under `src/ir` is the contract between every
stage; `docs/architecture.md` has the stage diagram and the dependency direction.

## Rules that a check cannot decide

- The IR is a contract. A change to `src/ir/*` is not done until `schemas/` (via
  `scripts/gen_schemas.py`), the fixtures in `fixtures/expected/` and `docs/ir/` agree. Review the
  `.mbti` diff deliberately: an unintended entry is a breaking change even when no test fails.
- Never guess an Access behaviour. Measure it (a real `.accdb` export, or a documented Microsoft
  rule) and write the measurement next to the rule it justifies.
  `fixtures/raw_dump/sample_orders` is synthetic: it proves plumbing, not Access semantics.
- Refuse an unimplemented construct by name (`NotSupported` / `NotImplemented` with a `feature`)
  and report it in the audit instead of answering a plausible wrong value. A wrong answer is a
  defect; a refusal is a backlog item.
- Keep the original. Normalised fields never replace `raw_sql`, `ExprText.raw` or the `extra`
  map; an unknown property is kept, not dropped.
- A comment states why the code is the way it is and what was measured, not what it does.
- Do not push to `main`; open a branch and let CI gate it.

Everything mechanical (target matrix, schema drift, dependency direction, fixture validity) is
enforced by `.github/workflows/ci.yml`; run the same commands listed there before a PR.
