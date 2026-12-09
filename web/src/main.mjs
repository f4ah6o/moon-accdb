import { exportDiagramToPdf } from "./pdf_export.mjs";

const worker = new Worker(new URL("./worker.mjs", import.meta.url), {
  type: "module",
});

const el = {
  btnLoadDemo: document.getElementById("btn-load-demo"),
  inputBaccdb: document.getElementById("input-baccdb"),
  inputFont: document.getElementById("input-font"),
  metaApp: document.getElementById("meta-app"),
  metaBackend: document.getElementById("meta-backend"),
  metaDbSize: document.getElementById("meta-dbsize"),
  metaFont: document.getElementById("meta-font"),
  selectReport: document.getElementById("select-report"),
  paramsBox: document.getElementById("params-box"),
  btnRun: document.getElementById("btn-run"),
  btnPdf: document.getElementById("btn-pdf"),
  zoomRange: document.getElementById("zoom-range"),
  zoomVal: document.getElementById("zoom-val"),
  pageSummary: document.getElementById("page-summary"),
  errorBanner: document.getElementById("error-banner"),
  statusBanner: document.getElementById("status-banner"),
  pagesContainer: document.getElementById("pages-container"),
};

const state = {
  reports: [],
  lastBdfDiagram: null,
  lastReportName: "",
  fallbackFont: null,
  fallbackFontLabel: "未設定",
};

function showError(code, message) {
  el.errorBanner.hidden = false;
  el.errorBanner.innerHTML = `<strong>[${escapeHtml(code)}]</strong> ${escapeHtml(message)}`;
}

function clearError() {
  el.errorBanner.hidden = true;
  el.errorBanner.textContent = "";
}

function showStatus(msg) {
  el.statusBanner.hidden = false;
  el.statusBanner.textContent = msg;
}

function clearStatus() {
  el.statusBanner.hidden = true;
  el.statusBanner.textContent = "";
}

function escapeHtml(s) {
  return String(s)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;");
}

function renderParamInputs(reportMeta) {
  el.paramsBox.innerHTML = "";
  if (!reportMeta || !reportMeta.params || reportMeta.params.length === 0) {
    return;
  }
  for (const p of reportMeta.params) {
    const wrap = document.createElement("div");
    wrap.className = "param-field";
    const label = document.createElement("label");
    let sourceDesc = p.name;
    if (Array.isArray(p.source) && p.source[0] === "FormRef") {
      sourceDesc = `${p.name} (${p.source[1].path.join("!")})`;
    }
    label.textContent = sourceDesc;
    const input = document.createElement("input");
    input.type = "text";
    input.dataset.paramName = p.name;
    // Convenient default for the sample_orders demo date filter.
    input.value = p.name === "param_0" ? "2026-11-01" : "";
    wrap.append(label, input);
    el.paramsBox.append(wrap);
  }
}

function collectParams() {
  const args = {};
  for (const input of el.paramsBox.querySelectorAll("input[data-param-name]")) {
    args[input.dataset.paramName] = input.value;
  }
  return args;
}

function applyZoom() {
  const pct = Number(el.zoomRange.value);
  el.zoomVal.textContent = `${pct}%`;
  const scale = pct / 100;
  for (const svg of el.pagesContainer.querySelectorAll(".page-sheet svg")) {
    const w = Number(svg.dataset.origWidth);
    const h = Number(svg.dataset.origHeight);
    if (w && h) {
      svg.style.width = `${w * scale}pt`;
      svg.style.height = `${h * scale}pt`;
    }
  }
}

function runSelectedReport() {
  const name = el.selectReport.value;
  if (!name) return;
  clearError();
  clearStatus();
  state.lastBdfDiagram = null;
  el.btnPdf.disabled = true;
  worker.postMessage({
    type: "RunReport",
    name,
    args: collectParams(),
  });
}

worker.onmessage = (event) => {
  const msg = event.data;
  if (msg.type === "Ready") {
    clearError();
    state.reports = msg.reports ?? [];
    el.metaApp.textContent = msg.manifest.app_name;
    el.metaBackend.textContent = msg.backend;
    el.metaDbSize.textContent = `${(msg.sqliteSize / 1024).toFixed(1)} KB`;
    el.selectReport.innerHTML = "";
    for (const r of state.reports) {
      const opt = document.createElement("option");
      opt.value = r.name;
      opt.textContent = `${r.name} (${r.record_source})`;
      el.selectReport.append(opt);
    }
    el.selectReport.disabled = state.reports.length === 0;
    el.btnRun.disabled = state.reports.length === 0;
    // Prefer MVP 1 clean report R_受注一覧 if present so demo opens immediately.
    const preferred = state.reports.find((r) => r.name === "R_受注一覧") ?? state.reports[0];
    if (preferred) {
      el.selectReport.value = preferred.name;
      renderParamInputs(preferred);
      runSelectedReport();
    }
    return;
  }
  if (msg.type === "ReportPages") {
    clearError();
    state.lastBdfDiagram = msg.bdfDiagram;
    state.lastReportName = msg.report;
    el.btnPdf.disabled = false;
    el.pageSummary.textContent = `ページ: ${msg.svgs.length} ページ (${msg.report})`;
    el.pagesContainer.innerHTML = "";
    msg.svgs.forEach((svgMarkup, idx) => {
      const wrap = document.createElement("div");
      const cap = document.createElement("div");
      cap.className = "page-label";
      cap.textContent = `Page ${idx + 1} / ${msg.svgs.length}`;
      const sheet = document.createElement("div");
      sheet.className = "page-sheet";
      sheet.innerHTML = svgMarkup;
      const svgEl = sheet.querySelector("svg");
      if (svgEl) {
        const vb = svgEl.getAttribute("viewBox")?.split(" ").map(Number);
        if (vb && vb.length === 4) {
          svgEl.dataset.origWidth = String(vb[2]);
          svgEl.dataset.origHeight = String(vb[3]);
        }
      }
      wrap.append(cap, sheet);
      el.pagesContainer.append(wrap);
    });
    applyZoom();
    return;
  }
  if (msg.type === "Error") {
    state.lastBdfDiagram = null;
    el.btnPdf.disabled = true;
    el.pagesContainer.innerHTML = "";
    el.pageSummary.textContent = "ページ: エラー";
    showError(msg.code ?? "ERROR", msg.message);
  }
};

async function openBaccdbBytes(bytes) {
  clearError();
  showStatus("パッケージ展開中…");
  worker.postMessage({ type: "OpenPackage", bytes }, [bytes.buffer]);
}

async function tryLoadDevFallbackFont() {
  try {
    const resp = await fetch("./demo/fallback-font.ttf");
    if (!resp.ok) return;
    const buf = await resp.arrayBuffer();
    if (buf.byteLength > 0) {
      state.fallbackFont = new Uint8Array(buf);
      state.fallbackFontLabel = `開発用システムフォント (${(buf.byteLength / 1024 / 1024).toFixed(1)} MB)`;
      el.metaFont.textContent = state.fallbackFontLabel;
    }
  } catch {
    // optional in production static hosting
  }
}

el.btnLoadDemo.addEventListener("click", async () => {
  try {
    const resp = await fetch("./demo/sample_orders.baccdb");
    if (!resp.ok) {
      throw new Error(`demo .baccdb fetch failed (${resp.status})`);
    }
    const bytes = new Uint8Array(await resp.arrayBuffer());
    await openBaccdbBytes(bytes);
  } catch (err) {
    showError("DEMO_LOAD", String(err?.message ?? err));
  }
});

el.inputBaccdb.addEventListener("change", async () => {
  const file = el.inputBaccdb.files?.[0];
  if (!file) return;
  const bytes = new Uint8Array(await file.arrayBuffer());
  await openBaccdbBytes(bytes);
});

el.inputFont.addEventListener("change", async () => {
  const file = el.inputFont.files?.[0];
  if (!file) return;
  state.fallbackFont = new Uint8Array(await file.arrayBuffer());
  state.fallbackFontLabel = `${file.name} (${(state.fallbackFont.byteLength / 1024).toFixed(0)} KB)`;
  el.metaFont.textContent = state.fallbackFontLabel;
});

el.selectReport.addEventListener("change", () => {
  const meta = state.reports.find((r) => r.name === el.selectReport.value);
  renderParamInputs(meta);
});

el.btnRun.addEventListener("click", runSelectedReport);
el.zoomRange.addEventListener("input", applyZoom);

el.btnPdf.addEventListener("click", async () => {
  if (!state.lastBdfDiagram) return;
  clearError();
  el.btnPdf.disabled = true;
  showStatus("bdf.mbt で PDF を生成中…");
  try {
    const pdf = await exportDiagramToPdf(state.lastBdfDiagram, {
      fallbackFont: state.fallbackFont ?? undefined,
      compress: true,
    });
    const blob = new Blob([pdf.bytes], { type: "application/pdf" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `${state.lastReportName || "report"}.pdf`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 5000);
    const warnNote =
      pdf.warnings.length > 0 ? ` / 警告: ${pdf.warnings.join("; ")}` : "";
    showStatus(
      `PDF 生成完了: ${pdf.pages} ページ / ${(pdf.bytes.byteLength / 1024).toFixed(1)} KB / 埋込フォント ${pdf.fonts}${warnNote}`,
    );
  } catch (err) {
    showError("PDF_EXPORT", String(err?.message ?? err));
    clearStatus();
  } finally {
    el.btnPdf.disabled = false;
  }
});

// Initialize optional dev fallback font on load
tryLoadDevFallbackFont();
