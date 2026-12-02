// Builds the delivery reports:
//   1. Renders every Graphviz source (diagrams/*.dot) to SVG.
//   2. Converts the Markdown report (src/*.md) to a styled HTML page.
//   3. Prints the HTML to PDF with a headless Chromium-based browser (Edge or Chrome).
//
// Usage:  cd tools && npm install && npm run build [-- delivery_1|delivery_2|delivery_3|delivery_4|final]

import { readFileSync, writeFileSync, readdirSync, existsSync } from "node:fs";
import { dirname, join, resolve, basename, relative } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { instance } from "@viz-js/viz";
import { Marked } from "marked";
import puppeteer from "puppeteer-core";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");

const DOCS = {
  delivery_1: {
    src: "delivery_1/src/group2_delivery1.md",
    out: "delivery_1/group2_delivery1.pdf",
    diagrams: "delivery_1/diagrams",
    footer: "Team 2 · DoorDash · Delivery 1 — Requirements & Workload Model",
  },
  delivery_2: {
    src: "delivery_2/src/group2_delivery2.md",
    out: "delivery_2/group2_delivery2.pdf",
    diagrams: "delivery_2/diagrams",
    footer: "Team 2 · DoorDash · Delivery 2 — Software Architecture",
  },
  delivery_3: {
    src: "delivery_3/src/group2_delivery3.md",
    out: "delivery_3/group2_delivery3.pdf",
    diagrams: "delivery_3/diagrams",
    footer: "Team 2 · DoorDash · Delivery 3 — Cloud Architecture & Scalability",
  },
  delivery_4: {
    src: "delivery_4/src/group2_delivery4.md",
    out: "delivery_4/group2_delivery4.pdf",
    diagrams: "delivery_4/diagrams",
    footer: "Team 2 · DoorDash · Delivery 4 — Prototype, Resilience & Final Architecture",
  },
  final: {
    src: "final_delivery/src/report/group2_final_delivery.md",
    out: "final_delivery/group2_final_delivery.pdf",
    diagrams: "final_delivery/diagrams",
    footer: "Team 2 · DoorDash · Final Delivery — Final Integrated Project Report",
  },
};

// Folder names may be "Delivery_N" or "delivery_N" (final repository layout): resolve case-insensitively.
function resolveCase(relPath) {
  let current = root;
  for (const part of relPath.split("/")) {
    const exact = join(current, part);
    if (existsSync(exact)) { current = exact; continue; }
    const match = existsSync(current) && readdirSync(current).find((n) => n.toLowerCase() === part.toLowerCase());
    current = join(current, match || part);
  }
  return current;
}

// <!-- INCLUDE relative/path.md --> inserts generated evidence (e.g. prototype runs) into a report.
function expandIncludes(md, baseDir) {
  // <!-- GALLERY relative/dir --> lists every PNG/JPG screenshot found in that folder.
  md = md.replace(/<!--\s*GALLERY\s+(\S+)\s*-->/g, (_, rel) => {
    const dir = join(baseDir, rel);
    const shots = existsSync(dir) ? readdirSync(dir).filter((f) => /\.(png|jpe?g)$/i.test(f)).sort() : [];
    if (!shots.length) {
      return `> **Screenshots pending:** add PNG files to \`${rel.replace(/^(\.\.\/)+/, "")}\` and rebuild this PDF.`;
    }
    return shots
      .map((f) => `![Screenshot — ${f.replace(/\.[^.]+$/, "").replace(/[_-]+/g, " ")}](${rel}/${f})`)
      .join("\n\n");
  });
  return md.replace(/<!--\s*INCLUDE\s+(\S+)\s*-->/g, (_, rel) => {
    const file = join(baseDir, rel);
    if (existsSync(file)) return readFileSync(file, "utf8").trim();
    return `> **Evidence pending:** \`${rel.replace(/^(\.\.\/)+/, "")}\` has not been generated yet. Run the prototype scripts (see \`prototype/README.md\`) and rebuild this PDF.`;
  });
}

const BROWSERS = [
  process.env.CHROME_PATH,
  "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
  "C:/Program Files/Microsoft/Edge/Application/msedge.exe",
  "C:/Program Files/Google/Chrome/Application/chrome.exe",
  "/usr/bin/google-chrome",
  "/usr/bin/chromium",
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
].filter(Boolean);

async function renderDiagrams(viz, dir) {
  const abs = join(root, dir);
  if (!existsSync(abs)) return;
  for (const file of readdirSync(abs).filter((f) => f.endsWith(".dot"))) {
    const svg = viz.renderString(readFileSync(join(abs, file), "utf8"), { format: "svg", engine: "dot" });
    writeFileSync(join(abs, file.replace(/\.dot$/, ".svg")), svg);
    console.log(`  diagram  ${dir}/${file} -> .svg`);
  }
}

function slug(text) {
  return text.toLowerCase().replace(/<[^>]+>/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
}

function markdownToHtml(md) {
  const headings = [];
  const marked = new Marked({ gfm: true });
  marked.use({
    renderer: {
      heading({ tokens, depth }) {
        const text = this.parser.parseInline(tokens);
        const id = slug(text);
        if (depth === 2 || depth === 3) headings.push({ depth, text, id });
        return `<h${depth} id="${id}">${text}</h${depth}>\n`;
      },
      image({ href, text }) {
        return `<figure><img src="${href}" alt="${text}"><figcaption>${text}</figcaption></figure>`;
      },
    },
  });
  let html = marked.parse(md);
  // Unwrap figures that marked placed inside paragraphs.
  html = html.replace(/<p>\s*(<figure>[\s\S]*?<\/figure>)\s*<\/p>/g, "$1");
  const toc = headings
    .map((h) => `<li class="toc-${h.depth}"><a href="#${h.id}">${h.text}</a></li>`)
    .join("\n");
  return html.replace("<!-- TOC -->", `<nav class="toc"><h2 class="toc-title">Table of Contents</h2><ul>${toc}</ul></nav>`);
}

// An SVG displayed through <img> may not load external files it references (Chrome blocks them),
// so figures such as Delivery 3's AWS diagram lose their icons. Embed those files as data URIs.
const MIME = { svg: "image/svg+xml", png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg" };
function inlineSvgFigures(html, htmlDir) {
  return html.replace(/<img src="([^"]+\.svg)"/g, (whole, src) => {
    if (/^(data:|https?:)/.test(src)) return whole;
    const svgPath = join(htmlDir, src);
    if (!existsSync(svgPath)) return whole;
    const svg = readFileSync(svgPath, "utf8");
    if (!/<image\b/.test(svg)) return whole;
    const inlined = svg.replace(/(<image\b[^>]*?\s(?:xlink:)?href=")([^"#][^"]*)"/g, (m, head, ref) => {
      if (/^(data:|https?:)/.test(ref)) return m;
      const file = join(dirname(svgPath), ref);
      const ext = ref.split(".").pop().toLowerCase();
      if (!existsSync(file) || !MIME[ext]) return m;
      return `${head}data:${MIME[ext]};base64,${readFileSync(file).toString("base64")}"`;
    });
    return `<img src="data:image/svg+xml;base64,${Buffer.from(inlined).toString("base64")}"`;
  });
}

async function build(key, viz, browser) {
  const doc = DOCS[key];
  console.log(`\n${key}`);
  await renderDiagrams(viz, relative(root, resolveCase(doc.diagrams)));
  const srcPath = resolveCase(doc.src);
  const css = readFileSync(join(here, "report.css"), "utf8");
  const body = inlineSvgFigures(
    markdownToHtml(expandIncludes(readFileSync(srcPath, "utf8"), dirname(srcPath))),
    dirname(srcPath),
  );
  const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>${basename(doc.out, ".pdf")}</title><style>${css}</style></head><body>${body}</body></html>`;
  const htmlPath = srcPath.replace(/\.md$/, ".html");
  writeFileSync(htmlPath, html);

  const page = await browser.newPage();
  await page.goto(pathToFileURL(htmlPath).href, { waitUntil: "networkidle0" });
  await page.pdf({
    path: resolveCase(doc.out),
    format: "Letter",
    printBackground: true,
    margin: { top: "0.8in", bottom: "0.8in", left: "0.85in", right: "0.85in" },
    displayHeaderFooter: true,
    headerTemplate: "<span></span>",
    footerTemplate: `<div style="font-size:8px;color:#666;width:100%;padding:0 0.85in;display:flex;justify-content:space-between;font-family:Segoe UI,Arial,sans-serif"><span>${doc.footer}</span><span><span class="pageNumber"></span> / <span class="totalPages"></span></span></div>`,
  });
  await page.close();
  console.log(`  pdf      ${doc.out}`);
}

const targets = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(DOCS);
const executablePath = BROWSERS.find((p) => existsSync(p));
if (!executablePath) throw new Error("No Chromium-based browser found; set CHROME_PATH.");
const viz = await instance();
const browser = await puppeteer.launch({ executablePath, headless: true });
try {
  for (const t of targets) await build(t, viz, browser);
} finally {
  await browser.close();
}
