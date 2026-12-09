# Stage 1 Extractor (Windows + MS Access)

`export_accdb.ps1` uses COM `Access.Application.SaveAsText` and DAO `CurrentDb()` to unpack an
`.accdb` into the UTF-8 `raw_dump/` format specified by `schemas/raw/*.schema.json`.

> **Unverified status:** This script was written in a Linux environment without MS Access.
> Before relying on it in production, run it against a real `.accdb` on Windows and validate
> the output with `node scripts/validate_schemas.mjs`.

## Usage (Windows PowerShell)

```powershell
pwsh -File extractor\export_accdb.ps1 -AccdbPath C:\path\to\app.accdb -OutDir .\raw_dump\app
```

Then compile on any OS (Windows / macOS / Linux):

```sh
moon build --target js --release
node scripts/build_baccdb.mjs ./raw_dump/app ./app.baccdb
```
