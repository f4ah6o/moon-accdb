///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) enum DataSourceConfig {
  SqliteOpfs(db_path~ : String)
  Memory
  RemoteSql(endpoint~ : String, dialect~ : String)
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct SourceInfo {
  accdb_file : String
  extractor : String
  extractor_version : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct StartupObject {
  kind : @common.ObjectKind
  name : String
}

///|
#derive(ToJson, FromJson, Eq, Debug)
pub(all) struct Manifest {
  format : String
  format_version : Int32
  app_name : String
  source : SourceInfo
  startup : StartupObject?
  datasource : DataSourceConfig
  objects : Array[@common.ObjectRef]
  assets : Array[String]
}

///|
pub fn Manifest::check(self : Manifest) -> Unit raise @common.IrError {
  if self.format != "baccdb" {
    raise @common.Invalid(
      "manifest.format must be \"baccdb\", got \{self.format}",
    )
  }
  @common.check_version(self.format_version)
}
