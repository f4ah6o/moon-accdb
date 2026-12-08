///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum ToWorker {
  OpenPackage(url~ : String)
  RunReport(name~ : String, args~ : Map[String, Json])
  OpenForm(name~ : String)
  Resume(call_id~ : Int32, value~ : Json)
  Cancel(call_id~ : Int32)
}

///|
/// `HostCall` + `ToWorker::Resume` are the only suspend/resume path of the VM: UI dialogs
/// and (Phase 2) remote DB calls are the same kind of effect (ADR-0002).
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum FromWorker {
  Ready(manifest~ : Json)
  ReportPages(@display.DisplayList)
  HostCall(call_id~ : Int32, kind~ : String, payload~ : Json)
  Error(code~ : String, message~ : String)
}
