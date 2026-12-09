# ADR-0004: Own DrawCommand display list; SVG native, PDF via bdf.mbt

Status: accepted (dependency mechanism resolved in MVP 1).

Layout produces absolute drawing commands (`DisplayList`, unit pt, top-left origin).
- SVG preview is emitted directly in pure MoonBit (`src/render/svg`).
- PDF output converts `DisplayList` into the multi-page JSON document of
  `bdf.mbt/plugin/diagram-bdf` (`src/render/pdf_bdf::to_bdf_diagram_json`), and the thin
  JS bridge (`web/src/pdf_export.mjs`) runs `encodeDiagramDocument` -> `bdf.mbt/pdf`
  (`exportPdf`) with TrueType/OpenType `fallbackFont` subsetting for Japanese.

Using the published npm package `bdf.mbt` avoids requiring `f4ah6o/bdf` on mooncakes or
fragile local path dependencies, keeps the MoonBit core dependency-free across `js`,
`wasm-gc`, and `native`, and works identically in Node and the browser. Preview and print
consume the same `DisplayList`, so they match.
