#!/usr/bin/env python3
"""Generate schemas/*.schema.json from one compact description of the IR wire format.

The wire format is what MoonBit's `#derive(ToJson, FromJson)` produces (measured, see
docs/ir/README.md): structs are objects (None fields omitted), unit variants are strings,
payload variants are `["Tag", positional..., {labeled}]`, Int64 is a decimal string.
CI runs this with --check, and the fixtures are validated against the output, so a
change to a MoonBit type that is not mirrored here fails.
"""
import json, os, sys

OUT = os.path.join(os.path.dirname(__file__), "..", "schemas")
R = lambda n: {"$ref": "#/$defs/" + n}
S = {"type": "string"}
I = {"type": "integer"}
N = {"type": "number"}
B = {"type": "boolean"}
I64 = {"type": "string", "pattern": "^-?[0-9]+$"}
J = {}
def A(x): return {"type": "array", "items": x}
EXTRA = {"type": "object", "additionalProperties": S}
def O(props, req=None):
    # `req` defaults to every property not wrapped in opt().
    required = [k for k, v in props.items() if not (isinstance(v, dict) and v.get("x-optional"))]
    clean = {k: {kk: vv for kk, vv in v.items() if kk != "x-optional"} if isinstance(v, dict) else v for k, v in props.items()}
    d = {"type": "object", "properties": clean, "additionalProperties": False}
    if required: d["required"] = required
    return d
def opt(x):
    x = dict(x); x["x-optional"] = True; return x
def enum(*cases):
    """cases: 'Unit' strings, or (tag, [positional schemas], {labeled props}|None)."""
    out = []
    for c in cases:
        if isinstance(c, str):
            out.append({"const": c}); continue
        tag, pos, lab = c
        items = [{"const": tag}] + list(pos)
        if lab is not None: items.append(O(lab))
        out.append({"type": "array", "prefixItems": items, "items": False, "minItems": len(items), "maxItems": len(items)})
    return {"oneOf": out}
def T(tag, pos=(), lab=None): return (tag, list(pos), lab)

D = {}
# ---- common
D["Pt"] = N
D["Rect"] = O({"left": R("Pt"), "top": R("Pt"), "width": R("Pt"), "height": R("Pt")})
D["Color"] = O({k: {"type": "integer", "minimum": 0, "maximum": 255} for k in "rgb"})
D["FontSpec"] = O({"family": S, "size_pt": N, "weight": I, "italic": B, "underline": B})
D["SourceRef"] = O({"file": S, "line": I, "col": I})
D["ObjectKind"] = {"enum": ["Table", "Query", "Form", "Report", "Module", "Macro"]}
D["ObjectRef"] = O({"kind": R("ObjectKind"), "name": S})
# ---- expr
D["Literal"] = enum("Null", T("Bool", [B]), T("Int", [I64]), T("Double", [N]), T("Currency", [I64]), T("Text", [S]), T("Date", [S]))
D["Expr"] = enum(T("Lit", [R("Literal")]), T("Ident", [A(S)]), T("BangRef", [A(S)]),
                 T("Call", [], {"name": S, "args": A(R("Expr"))}),
                 T("Unary", [R("Expr")], {"op": S}), T("Binary", [R("Expr"), R("Expr")], {"op": S}),
                 T("Param", [], {"name": S}))
D["ExprText"] = O({"raw": S, "ast": opt(R("Expr"))})
# ---- schema
D["AccessType"] = enum("Memo", "Byte", "Integer", "Long", "Single", "Double", "Currency", "DateTime", "YesNo",
                       "AutoNumber", "Guid", "OleObject", "Attachment", "Hyperlink",
                       T("Text", [], {"size": I}), T("Decimal", [], {"precision": I, "scale": I}),
                       T("Calculated", [], {"expr": R("ExprText")}), T("MultiValue", [], {"of": R("AccessType")}))
D["ColumnDef"] = O({"name": S, "access_type": R("AccessType"), "sqlite_type": S, "required": B, "allow_zero_length": B,
                    "default_value": opt(R("ExprText")), "validation_rule": opt(R("ExprText")), "caption": opt(S),
                    "description": opt(S), "ordinal": I, "extra": EXTRA})
D["IndexColumn"] = O({"column": S, "descending": B})
D["IndexDef"] = O({"name": S, "columns": A(R("IndexColumn")), "primary": B, "unique": B})
D["FieldPair"] = O({"field": S, "foreign_field": S})
D["RelationDef"] = O({"name": S, "table": S, "foreign_table": S, "fields": A(R("FieldPair")), "enforce": B,
                      "cascade_update": B, "cascade_delete": B})
D["LinkInfo"] = O({"connect": S, "source_table": S})
D["TableDef"] = O({"name": S, "columns": A(R("ColumnDef")), "indexes": A(R("IndexDef")), "link": opt(R("LinkInfo"))})
D["SchemaIr"] = O({"ir_version": {"const": 1}, "tables": A(R("TableDef")), "relations": A(R("RelationDef"))})
# ---- query
D["QueryKind"] = {"enum": ["Select", "Union", "Crosstab", "Append", "Update", "Delete", "MakeTable", "PassThrough", "Ddl"]}
D["ParamSource"] = enum(T("FormRef", [], {"path": A(S)}), T("Declared", [], {"prompt": S}), T("Prompt", [], {"prompt": S}))
D["QueryParam"] = O({"name": S, "placeholder": S, "source": R("ParamSource"), "access_type": opt(R("AccessType"))})
D["CrosstabIr"] = O({"row_headers": A(R("ExprText")), "column_header": R("ExprText"), "value": R("ExprText"),
                     "aggregate": S, "fixed_columns": opt(A(S))})
D["CompileStatus"] = enum("Compiled", "Pending", T("Unsupported", [], {"features": A(S)}))
D["QueryIr"] = O({"ir_version": {"const": 1}, "name": S, "kind": R("QueryKind"), "raw_sql": S, "sqlite_sql": opt(S),
                  "postgres_sql": opt(S), "params": A(R("QueryParam")), "dependencies": A(R("ObjectRef")),
                  "functions_used": A(S), "crosstab": opt(R("CrosstabIr")), "status": R("CompileStatus")})
# ---- report / form
D["SectionKind"] = enum("ReportHeader", "PageHeader", "Detail", "PageFooter", "ReportFooter",
                        T("GroupHeader", [], {"level": I}), T("GroupFooter", [], {"level": I}))
D["Handler"] = enum(T("VbaProc", [], {"module_name": S, "proc_name": S}), T("Expr", [R("ExprText")]), T("Macro", [S]))
D["EventBinding"] = O({"event": S, "handler": R("Handler")})
D["BorderSpec"] = O({"style": S, "width": R("Pt"), "color": opt(R("Color"))})
D["SectionIr"] = O({"kind": R("SectionKind"), "name": S, "height": R("Pt"), "can_grow": B, "can_shrink": B,
                    "force_new_page": S, "keep_together": B, "visible": B, "back_color": opt(R("Color")),
                    "events": A(R("EventBinding")), "extra": EXTRA})
D["GroupIr"] = O({"expr": R("ExprText"), "descending": B, "group_on": S, "interval": I, "has_header": B,
                  "has_footer": B, "keep_together": S})
D["ControlType"] = enum("Label", "TextBox", "Line", "Rectangle", "Image", "CheckBox", "SubReport", "PageBreak",
                        "BoundObjectFrame", T("Unknown", [S]))
D["ControlIr"] = O({"name": S, "control_type": R("ControlType"), "section": S, "rect": R("Rect"),
                    "control_source": opt(R("ExprText")), "caption": opt(S), "format": opt(S), "decimal_places": opt(I),
                    "font": opt(R("FontSpec")), "fore_color": opt(R("Color")), "back_color": opt(R("Color")),
                    "text_align": opt(S), "border": opt(R("BorderSpec")), "can_grow": B, "can_shrink": B,
                    "running_sum": S, "hide_duplicates": B, "visible": B, "events": A(R("EventBinding")), "extra": EXTRA})
D["PageSpec"] = O({"width_mm": N, "height_mm": N, "orientation": S, "margin_top_mm": N, "margin_right_mm": N,
                   "margin_bottom_mm": N, "margin_left_mm": N, "body_width": R("Pt")})
D["ReportIr"] = O({"ir_version": {"const": 1}, "name": S, "page_mm": R("PageSpec"), "record_source": S,
                   "groups": A(R("GroupIr")), "sections": A(R("SectionIr")), "controls": A(R("ControlIr")),
                   "code_behind": opt(S), "source": R("SourceRef"), "extra": EXTRA})
D["FormView"] = {"enum": ["Single", "Continuous", "Datasheet"]}
_lst = {"row_source": S, "bound_column": I, "column_count": I}
D["FormControlType"] = enum("Label", "TextBox", "CheckBox", "CommandButton", "OptionGroup", "TabControl", "TabPage",
                            "Image", "Line", "Rectangle", T("ComboBox", [], _lst), T("ListBox", [], _lst),
                            T("SubForm", [], {"source_object": S, "link_master": S, "link_child": S}),
                            T("Unknown", [S]))
D["FormControlIr"] = O({"name": S, "control_type": R("FormControlType"), "rect": R("Rect"),
                        "control_source": opt(R("ExprText")), "caption": opt(S), "font": opt(R("FontSpec")),
                        "visible": B, "enabled": B, "events": A(R("EventBinding")), "extra": EXTRA})
D["FormIr"] = O({"ir_version": {"const": 1}, "name": S, "record_source": S, "default_view": R("FormView"),
                 "allow_edits": B, "allow_additions": B, "allow_deletions": B, "width": R("Pt"),
                 "controls": A(R("FormControlIr")), "code_behind": opt(S), "source": R("SourceRef"), "extra": EXTRA})
# ---- vba
D["ModuleKind"] = enum("Standard", "Class", T("FormModule", [S]), T("ReportModule", [S]))
D["ParamIr"] = O({"name": S, "type_name": opt(S), "by_ref": B, "optional": B, "default_value": opt(S), "param_array": B})
D["DeclareIr"] = O({"name": S, "library": S, "alias_name": opt(S), "raw": S})
D["ProcIr"] = O({"name": S, "proc_kind": S, "visibility": S, "params": A(R("ParamIr")), "return_type": opt(S),
                 "span": R("SourceRef"), "body": opt(J)})
D["VbaModuleIr"] = O({"name": S, "kind": R("ModuleKind"), "option_explicit": B, "option_compare": S,
                      "declares": A(R("DeclareIr")), "procs": A(R("ProcIr")), "raw_source": S})
D["VbaIr"] = O({"ir_version": {"const": 1}, "modules": A(R("VbaModuleIr"))})
D["ExportedFn"] = O({"module_name": S, "name": S, "params": A(R("ParamIr")), "return_type": opt(S), "callable_from": A(S)})
D["VbaExports"] = O({"ir_version": {"const": 1}, "functions": A(R("ExportedFn"))})
# ---- audit
D["Severity"] = {"enum": ["Info", "Warning", "Blocker"]}
D["Finding"] = O({"rule": S, "severity": R("Severity"), "object": R("ObjectRef"), "at": opt(R("SourceRef")),
                  "message": S, "evidence": S, "suggestion": opt(S)})
D["LineageEdge"] = O({"from": R("ObjectRef"), "to": R("ObjectRef"), "via": S})
D["AuditSummary"] = O({k: I for k in ["tables", "queries", "forms", "reports", "modules", "info", "warnings", "blockers", "difficulty_score"]})
D["AuditReport"] = O({"ir_version": {"const": 1}, "source_name": S, "summary": R("AuditSummary"),
                      "findings": A(R("Finding")), "unused_objects": A(R("ObjectRef")), "lineage": A(R("LineageEdge"))})
# ---- display
D["DrawCommand"] = enum(
    T("Text", [], {"rect": R("Rect"), "text": S, "font": R("FontSpec"), "color": R("Color"), "align": S, "valign": S, "clip": B}),
    T("Line", [], {"x1": R("Pt"), "y1": R("Pt"), "x2": R("Pt"), "y2": R("Pt"), "width": R("Pt"), "color": R("Color"), "dash": A(N)}),
    T("Rect", [], {"rect": R("Rect"), "fill": opt(R("Color")), "stroke": opt(R("Color")), "stroke_width": R("Pt")}),
    T("Image", [], {"rect": R("Rect"), "asset": S, "fit": S}))
D["DisplayPage"] = O({"number": I, "width": R("Pt"), "height": R("Pt"), "commands": A(R("DrawCommand"))})
D["DisplayList"] = O({"ir_version": {"const": 1}, "report": S, "pages": A(R("DisplayPage")), "fonts": A(S)})
# ---- manifest
D["DataSourceConfig"] = enum("Memory", T("SqliteOpfs", [], {"db_path": S}), T("RemoteSql", [], {"endpoint": S, "dialect": S}))
D["SourceInfo"] = O({"accdb_file": S, "extractor": S, "extractor_version": S})
D["StartupObject"] = O({"kind": R("ObjectKind"), "name": S})
D["Manifest"] = O({"format": {"const": "baccdb"}, "format_version": {"const": 1}, "app_name": S, "source": R("SourceInfo"),
                   "startup": opt(R("StartupObject")), "datasource": R("DataSourceConfig"),
                   "objects": A(R("ObjectRef")), "assets": A(S)})
# ---- protocol
D["ToWorker"] = enum(T("OpenPackage", [], {"url": S}), T("RunReport", [], {"name": S, "args": {"type": "object"}}),
                     T("OpenForm", [], {"name": S}), T("Resume", [], {"call_id": I, "value": J}), T("Cancel", [], {"call_id": I}))
D["FromWorker"] = enum(T("Ready", [], {"manifest": J}), T("ReportPages", [R("DisplayList")]),
                       T("HostCall", [], {"call_id": I, "kind": S, "payload": J}), T("Error", [], {"code": S, "message": S}))

ROOTS = {"manifest": "Manifest", "schema": "SchemaIr", "query": "QueryIr", "report": "ReportIr", "form": "FormIr",
         "vba-ir": "VbaIr", "vba-exports": "VbaExports", "audit-report": "AuditReport", "display-list": "DisplayList",
         "protocol-to-worker": "ToWorker", "protocol-from-worker": "FromWorker"}

def schema_for(name, root):
    return {"$schema": "https://json-schema.org/draft/2020-12/schema",
            "$id": f"https://github.com/f4ah6o/moon-accdb/schemas/{name}.schema.json",
            "title": root, "$ref": "#/$defs/" + root, "$defs": D}

# ---- raw_dump contract (Stage 1 output; DAO codes are recorded verbatim)
RAW = {
 "raw-schema": {"$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://github.com/f4ah6o/moon-accdb/schemas/raw/raw-schema.schema.json", "title": "raw_dump/schema.json",
  "type": "object", "additionalProperties": False, "required": ["raw_version", "tables", "relations"],
  "properties": {"raw_version": {"const": 1},
   "tables": A({"type": "object", "additionalProperties": False, "required": ["name", "columns", "indexes"],
     "properties": {"name": S, "connect": {"type": ["string", "null"]}, "source_table": {"type": ["string", "null"]},
      "columns": A({"type": "object", "additionalProperties": False,
        "required": ["name", "dao_type", "attributes", "required", "allow_zero_length", "ordinal"],
        "properties": {"name": S, "dao_type": I, "size": {"type": ["integer", "null"]}, "attributes": I, "required": B,
                       "allow_zero_length": B, "default_value": {"type": ["string", "null"]},
                       "validation_rule": {"type": ["string", "null"]}, "ordinal": I}}),
      "indexes": A({"type": "object", "additionalProperties": False, "required": ["name", "fields", "primary", "unique"],
        "properties": {"name": S, "fields": A({"type": "array", "prefixItems": [S, B], "items": False}), "primary": B, "unique": B}})}}),
   "relations": A({"type": "object", "additionalProperties": False, "required": ["name", "table", "foreign_table", "fields", "attributes"],
     "properties": {"name": S, "table": S, "foreign_table": S, "attributes": I,
                    "fields": A({"type": "array", "prefixItems": [S, S], "items": False})}})}},
 "raw-data-row": {"$schema": "https://json-schema.org/draft/2020-12/schema",
  "$id": "https://github.com/f4ah6o/moon-accdb/schemas/raw/raw-data-row.schema.json",
  "title": "raw_dump/data/*.jsonl (one row per line)", "type": "object",
  "description": "Column name -> value. Currency is a decimal string with 4 fractional digits, dates are ISO-8601 local strings, Yes/No is a JSON boolean, Null is null."},
}

def outputs():
    for name, root in ROOTS.items():
        yield f"{name}.schema.json", schema_for(name, root)
    for name, s in RAW.items():
        yield f"raw/{name}.schema.json", s

def main():
    check = "--check" in sys.argv
    bad = 0
    for rel, obj in outputs():
        text = json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=False) + "\n"
        path = os.path.join(OUT, rel)
        if check:
            if not os.path.exists(path) or open(path, encoding="utf-8").read() != text:
                print("stale:", rel); bad += 1
        else:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, "w", encoding="utf-8", newline="\n").write(text)
    sys.exit(1 if bad else 0)

main()
