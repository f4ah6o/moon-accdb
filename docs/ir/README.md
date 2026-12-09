# IR reference

All IR files carry `"ir_version": 1`. A reader refuses any other value.

## Wire format (measured)

The JSON is what MoonBit's `#derive(ToJson, FromJson)` produces. The derive arguments are marked
unstable upstream, so the format is pinned by the fixtures instead:

| MoonBit | JSON |
| --- | --- |
| struct | object; `None` fields are omitted; unknown or missing required keys are errors |
| unit variant | `"Detail"` |
| variant with labelled fields | `["Text", {"size": 50}]` |
| variant with positional payload | `["Ident", ["T", "F"]]`; both: `["Binary", lhs, rhs, {"op": "+"}]` |
| `Int64` | decimal string `"3"` (lossless in JS) |
| `Pt` | bare number (manual impl; the derived `["Pt", 12.5]` would be noise) |

Decoding then re-encoding must reproduce the input exactly (`accdbc validate`), so a field that
is dropped or defaulted is a failure, not a silent change.

## Files

| IR | Package | File | Notes |
| --- | --- | --- | --- |
| Schema | `ir/schema` | `db/schema.json` | type map below |
| Query | `ir/query` | `queries/*.query.json` | `raw_sql` kept; `params` replace `[Forms]![F]![c]` with `:param_N`; crosstab has its own IR |
| Report | `ir/report` | `reports/*.report.json` | controls are flat and name their `section`; lengths in pt |
| Form | `ir/form` | `forms/*.form.json` | shares `Rect`, `FontSpec`, `EventBinding` with reports |
| VBA | `ir/vba` | `vba/ir.json` | `ProcIr.body` is `null` in version 1 (statement AST arrives with the VM in MVP2, with a version bump) |
| Audit | `ir/audit` | `audit_report.json` | no timestamp, so it diffs in Git |
| Display list | `ir/display` | (runtime) | origin top-left, pt; the only input of SVG and PDF output |
| Protocol | `ir/protocol` | (runtime) | `HostCall`/`Resume` is the only suspend path |

Field names deviate from the design sketch where a name is a MoonBit keyword or ambiguous:
`type_` is `control_type`, `module` is `module_name`, `alias` is `alias_name`.

## Type map (Access to SQLite)

| Access | `sqlite_type` | Representation |
| --- | --- | --- |
| AutoNumber | `INTEGER PRIMARY KEY` | |
| Text, Memo, Hyperlink, Guid | `TEXT` | |
| Byte, Integer, Long | `INTEGER` | |
| Single, Double | `REAL` | |
| Currency | `INTEGER` | scaled by 10^4; never a float (rounding) |
| Decimal | `TEXT` | decimal string |
| Date/Time | `TEXT` | ISO-8601; Access serial values convert through `datasource` (MVP1) |
| Yes/No | `INTEGER` | 0 / 1 |
| OLE Object, Attachment | `BLOB` | |

The type map is a design decision; the Access side (DAO codes, `dbAutoIncrField`) is recorded
verbatim by the extractor in `raw_dump/schema.json` (`schemas/raw/`).
