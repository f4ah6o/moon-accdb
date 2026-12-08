# Synthetic fixtures

`sample_orders` is **synthetic**. It follows the layout of `schemas/raw/*.schema.json` and the
SaveAsText `Begin ... End` shape as documented, but no Access installation was available to
export it, so property names and section keywords are not yet measured against a real dump.
Replace it with a real `export_accdb.ps1` output in MVP1 and let the golden tests decide.
