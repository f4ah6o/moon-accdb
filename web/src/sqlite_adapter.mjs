import sqlite3InitModule from "@sqlite.org/sqlite-wasm";

/**
 * Browser Web Worker DataSource adapter backed by `@sqlite.org/sqlite-wasm`.
 * Prefers OPFS SAH Pool VFS (synchronous OPFS access without requiring COOP/COEP
 * SharedArrayBuffer headers) and falls back to an in-memory deserialized database
 * when OPFS is unavailable.
 */
export class SqliteWorkerAdapter {
  constructor() {
    this.sqlite3 = null;
    this.poolUtil = null;
    this.db = null;
    this.backend = "uninitialized";
  }

  async init() {
    if (this.sqlite3) return;
    this.sqlite3 = await sqlite3InitModule({
      print: () => {},
      printErr: (msg) => console.warn("[sqlite-wasm]", msg),
    });
    if (typeof this.sqlite3.installOpfsSAHPoolVfs === "function") {
      try {
        this.poolUtil = await this.sqlite3.installOpfsSAHPoolVfs({
          initialCapacity: 4,
          directory: "/moon-accdb-opfs",
          clearOnInit: false,
        });
      } catch (err) {
        console.warn("[sqlite-wasm] OPFS SAH Pool unavailable, using memory fallback:", err);
        this.poolUtil = null;
      }
    }
  }

  async loadDatabaseBytes(sqliteBytes) {
    await this.init();
    this.close();
    const bytes = sqliteBytes instanceof Uint8Array ? sqliteBytes : new Uint8Array(sqliteBytes);
    if (this.poolUtil && bytes.byteLength > 0) {
      try {
        const dbName = "/active.sqlite";
        await this.poolUtil.importDb(dbName, bytes);
        this.db = new this.poolUtil.OpfsSAHPoolDb(dbName);
        this.backend = "SQLite OPFS (SAH Pool)";
        return this.backend;
      } catch (err) {
        console.warn("[sqlite-wasm] OPFS importDb failed, falling back to :memory::", err);
      }
    }
    this.db = new this.sqlite3.oo1.DB(":memory:");
    if (bytes.byteLength > 0) {
      const p = this.sqlite3.wasm.allocFromTypedArray(bytes);
      const rc = this.sqlite3.capi.sqlite3_deserialize(
        this.db.pointer,
        "main",
        p,
        bytes.byteLength,
        bytes.byteLength,
        this.sqlite3.capi.SQLITE_DESERIALIZE_FREEONCLOSE |
          this.sqlite3.capi.SQLITE_DESERIALIZE_RESIZEABLE,
      );
      if (rc !== 0) {
        throw new Error(`sqlite3_deserialize failed with rc=${rc}`);
      }
    }
    this.backend = "SQLite Memory (fallback)";
    return this.backend;
  }

  /**
   * Synchronous query callback passed into MoonBit's `accdb_run_report`.
   */
  queryJson(sql, paramsJson) {
    if (!this.db) {
      return JSON.stringify({ error: "No database loaded" });
    }
    try {
      const params = JSON.parse(paramsJson);
      const stmt = this.db.prepare(sql);
      try {
        if (Array.isArray(params) && params.length > 0) {
          stmt.bind(params);
        }
        const columns = stmt.getColumnNames();
        const rows = [];
        while (stmt.step()) {
          rows.push(stmt.get([]));
        }
        return JSON.stringify({ columns, rows });
      } finally {
        stmt.finalize();
      }
    } catch (err) {
      return JSON.stringify({ error: String(err?.message ?? err) });
    }
  }

  close() {
    if (this.db) {
      try {
        this.db.close();
      } catch {
        // ignore close error
      }
      this.db = null;
    }
  }
}
