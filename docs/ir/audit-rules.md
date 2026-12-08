# Audit rules

Rule ids used in `Finding.rule`. Detection is implemented in MVP2; the ids and severities are
fixed now so fixtures and consumers can rely on them.

| Rule | Severity | Detects | Suggested replacement |
| --- | --- | --- | --- |
| `vba.com.create_object` | Blocker | `CreateObject("Excel.Application" / "Word.Application" / "Outlook.Application" ...)` | CSV/XLSX download hook; mail via webhook/API |
| `vba.fso` | Blocker | `Scripting.FileSystemObject` | browser file APIs or download |
| `vba.win32.declare` | Blocker | `Declare [PtrSafe] Function/Sub` | modern UI/service component |
| `vba.shell` | Blocker | `Shell`, `WScript.Shell` | none in browser |
| `vba.activex` | Blocker | ActiveX controls in forms | modern UI component |
| `path.local_absolute` | Warning | `C:\...`, UNC paths in literals | configurable storage / download |
| `schema.linked_table` | Blocker | table with a `connect` string | external DataSource adapter |
| `sql.unsupported` | Warning | SQL construct the transpiler refuses | rewrite or handle at run time |
| `prop.unknown` | Info | SaveAsText property kept in `extra` | none |

Out of scope by design (detected, not converted): COM integration, Win32/ActiveX, simultaneous
editing in Phase 1, Access user-level security (moves to the web side: IdP/BaaS/external DB).
