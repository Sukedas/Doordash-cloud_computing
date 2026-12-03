# Final Delivery — Final Integrated Project

Team 2 · DoorDash · Cloud Computing 2026-III · Universidad Distrital Francisco José de Caldas

The course project ends with the **Final Integrated Project**: the AWS Academy prototype, the revised architecture and a
comprehensive final report (*CourseProject.pdf*). Period III is graded as **Paper + Poster (5 %)**,
**Report + Implementation (15 %)** and **Presentation (10 %)** (*CourseDescription.pdf*). This folder holds those
documents. The implementation is in [`../prototype/`](../prototype/) and the earlier deliveries are in `../delivery_1/` to `../delivery_4/`.

| File | What it is |
|---|---|
| [`group2_final_delivery.pdf`](group2_final_delivery.pdf) | **Final Integrated Project Report**: requirements → final software and cloud architecture → prototype and evidence → resilience → quantitative analysis → cost → end-to-end traceability → lessons |
| [`group2_paper.pdf`](group2_paper.pdf) | 5-page IEEE conference paper, written on the course template (`PaperTemplate.zip`) |
| [`group2_poster.pdf`](group2_poster.pdf) | A0 portrait poster |
| [`group2_presentation.pdf`](group2_presentation.pdf) | 18-slide, 16:9 deck for the final presentation (≈ 15 min) |
| `src/report/` | Report source (Markdown), built by `tools/build.mjs` (`npm run build -- final`) |
| `src/paper/`, `src/poster/`, `src/presentation/` | LaTeX sources, built by `tools/build_latex.sh`. The presentation folder also has `speaker_notes.md` |
| `diagrams/` | Graphviz sources (`.dot`) and SVGs, plus `make_charts.py`, which generates the two charts from `delivery_4/cost/*.csv` |
| `traceability/requirements_traceability.csv` | FR-01 – FR-12 and NFR-01 – NFR-19 → services → ADRs → AWS → validation → status |
| `defense/guia_defensa_individual.md` | Internal preparation guide for the individual questions (Spanish, not part of the submission) |

## Rebuilding

```sh
cd tools && npm install && npm run build -- delivery_4 final   # report PDFs (needs Edge or Chrome)
bash tools/build_latex.sh                                     # paper, poster, slides (TeX Live / MiKTeX)
python final_delivery/diagrams/make_charts.py .               # charts (matplotlib), from the repository root
```

Sections 7 and 8 of the report embed the evidence of the campaign run on the **Floci** AWS emulator
(`prototype/floci/run_floci.sh` → `delivery_4/evidence/floci/`), labelled as emulator measurements. The same scripts
write to `delivery_4/evidence/` in AWS Academy (`prototype/run_all.sh`). Rebuild the report after every run.
