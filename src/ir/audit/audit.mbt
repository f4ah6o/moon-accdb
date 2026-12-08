///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum Severity {
  Info
  Warning
  Blocker
}

///|
/// `rule` ids are listed in docs/ir/audit-rules.md, e.g. `vba.com.create_object`,
/// `vba.win32.declare`, `vba.fso`, `vba.shell`, `path.local_absolute`, `sql.unsupported`,
/// `schema.linked_table`, `prop.unknown`.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct Finding {
  rule : String
  severity : Severity
  object : @common.ObjectRef
  at : @common.SourceRef?
  message : String
  evidence : String
  suggestion : String?
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct LineageEdge {
  from : @common.ObjectRef
  to : @common.ObjectRef
  via : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct AuditSummary {
  tables : Int32
  queries : Int32
  forms : Int32
  reports : Int32
  modules : Int32
  info : Int32
  warnings : Int32
  blockers : Int32
  difficulty_score : Int32
}

///|
/// No timestamp on purpose: the report is diffed in Git, so it must be reproducible.
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct AuditReport {
  ir_version : Int32
  source_name : String
  summary : AuditSummary
  findings : Array[Finding]
  unused_objects : Array[@common.ObjectRef]
  lineage : Array[LineageEdge]
}
