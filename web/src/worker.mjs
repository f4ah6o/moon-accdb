import {
  accdb_open_package,
  accdb_run_report,
} from "../../_build/js/release/build/js_bridge/js_bridge.js";
import { SqliteWorkerAdapter } from "./sqlite_adapter.mjs";

const adapter = new SqliteWorkerAdapter();

self.onmessage = async (event) => {
  const msg = event.data;
  try {
    if (msg.type === "OpenPackage") {
      const zipBytes =
        msg.bytes instanceof Uint8Array ? msg.bytes : new Uint8Array(msg.bytes);
      const opened = accdb_open_package(zipBytes);
      if (!opened.ok) {
        self.postMessage({
          type: "Error",
          code: "OPEN_FAILED",
          message: opened.error,
        });
        return;
      }
      const backend = await adapter.loadDatabaseBytes(opened.sqlite_bytes);
      const meta = JSON.parse(opened.meta_json);
      self.postMessage({
        type: "Ready",
        manifest: meta.manifest,
        reports: meta.reports,
        backend,
        sqliteSize: opened.sqlite_bytes.byteLength,
      });
      return;
    }
    if (msg.type === "RunReport") {
      const raw = accdb_run_report(
        msg.name,
        JSON.stringify(msg.args ?? {}),
        (sql, paramsJson) => adapter.queryJson(sql, paramsJson),
      );
      const res = JSON.parse(raw);
      if (!res.ok) {
        self.postMessage({
          type: "Error",
          code: res.code ?? "RUN_FAILED",
          message: res.error,
          report: msg.name,
        });
        return;
      }
      self.postMessage({
        type: "ReportPages",
        report: msg.name,
        displayList: res.display_list,
        svgs: res.svgs,
        bdfDiagram: res.bdf_diagram,
      });
      return;
    }
    self.postMessage({
      type: "Error",
      code: "UNKNOWN_MSG",
      message: `Unknown worker message: ${msg?.type}`,
    });
  } catch (err) {
    self.postMessage({
      type: "Error",
      code: "WORKER_EXCEPTION",
      message: String(err?.message ?? err),
    });
  }
};
