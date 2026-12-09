import { encodeDiagramDocument } from "bdf.mbt/plugin/diagram-bdf";
import { exportPdf } from "bdf.mbt/pdf";

/**
 * Convert the BDF diagram JSON emitted by MoonBit (`render/pdf_bdf::to_bdf_diagram_json`)
 * into a genuine PDF via `bdf.mbt` (`encodeDiagramDocument` -> `exportPdf`).
 *
 * @param {object} diagramDoc - Multi-page diagram document (`{ source, title, pages }`)
 * @param {{ fallbackFont?: Uint8Array, compress?: boolean }} [options]
 * @returns {Promise<{ bytes: Uint8Array, bdfBytes: Uint8Array, pages: number, fonts: number, warnings: string[] }>}
 */
export async function exportDiagramToPdf(diagramDoc, options = {}) {
  const bdfBytes = await encodeDiagramDocument(diagramDoc);
  const pdfOptions = {
    compress: options.compress ?? true,
  };
  if (options.fallbackFont instanceof Uint8Array && options.fallbackFont.length > 0) {
    pdfOptions.fallbackFont = options.fallbackFont;
  }
  const result = await exportPdf(bdfBytes, pdfOptions);
  return {
    bytes: result.bytes,
    bdfBytes,
    pages: result.pages,
    fonts: result.fonts,
    warnings: result.warnings,
  };
}
