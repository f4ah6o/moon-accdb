# ADR-0004: Own DrawCommand display list; SVG native, PDF via bdf.mbt
Status: accepted. Layout produces absolute drawing commands (pt, top-left origin). SVG is rendered
here; PDF is produced by converting to a BDF display list and using `f4ah6o/bdf` `export/pdf`
(font embedding for Japanese). Preview and print share one input, so they match. Open: how the
dependency on bdf.mbt is taken (mooncakes, path or git) is decided in MVP1.
