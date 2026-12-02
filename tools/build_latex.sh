#!/usr/bin/env bash
# Builds the Final Delivery LaTeX documents (paper, poster, presentation) and copies the PDFs
# to final_delivery/. Requires TeX Live or MiKTeX with latexmk, IEEEtran (texlive-publishers),
# tikzposter, qrcode and beamer. Charts: python final_delivery/diagrams/make_charts.py .  (matplotlib)
# Diagram PDFs for LaTeX are converted from the SVGs with rsvg-convert when it is available.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FD="$ROOT/final_delivery"
FIG="$FD/src/paper/figures"

if command -v rsvg-convert >/dev/null; then
  for f in project_arc final_service_architecture final_global_architecture; do
    rsvg-convert -f pdf "$FD/diagrams/$f.svg" -o "$FIG/$f.pdf"
  done
  for f in prototype_slice regional_cell_v2; do
    rsvg-convert -f pdf "$ROOT/delivery_4/diagrams/$f.svg" -o "$FIG/$f.pdf"
  done
fi

build() {  # dir file
  (cd "$FD/src/$1" && latexmk -pdf -interaction=nonstopmode -halt-on-error "$2.tex" >/dev/null \
     && cp "$2.pdf" "$FD/$2.pdf" && latexmk -c >/dev/null && rm -f "$2.pdf" ./*.nav ./*.snm ./*.vrb ./*.bbl)
  echo "  pdf  final_delivery/$2.pdf"
}
build paper group2_paper
build poster group2_poster
build presentation group2_presentation
