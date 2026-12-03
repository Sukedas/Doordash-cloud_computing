# Plan del Final Delivery — Grupo 2 · DoorDash / Food Delivery

Cloud Computing 2026-III · Universidad Distrital · Prof. Carlos Andrés Sierra
Carpeta de trabajo: `group2_final_delivery/` (repositorio final completo, listo para el tag `v1.0-final`)

---

## 1. Qué es el Final Delivery

El enunciado general (`CourseProject.pdf`) define cinco entregables: D1, D2, D3, D4 y el **Final Integrated Project (Final Delivery)**:
*"AWS Academy prototype, revised architecture, and comprehensive final report"*.
Además, `CourseDescription.pdf` (diapositiva *Grades Percentages*) fija la evaluación del **Periodo III — Application & Impact Evaluation**:

| Componente del Periodo III | Peso | Entregable que lo cubre en esta carpeta |
|---|---:|---|
| Paper + Poster | 5 % | `final_delivery/group2_paper.pdf` (plantilla IEEE del profesor, `PaperTemplate.zip`) + `final_delivery/group2_poster.pdf` |
| Report + Implementation | 15 % | `final_delivery/group2_final_delivery.pdf` (informe integral) + `prototype/` (vertical slice AWS Academy) + repositorio con `delivery_1..4/` |
| Presentation | 10 % | `final_delivery/group2_presentation.pdf` (diapositivas) + guía de defensa individual |

Reglas que aplican a todo (CourseProject, D4 y CourseDescription): documentos **en inglés**, diagramas con notación estándar (C4/UML/AWS), costos citando precios oficiales con fecha, prototipo **reproducible solo con el README**, repositorio en GitHub con **tag `v1.0-final`**, y **cada integrante debe poder defender cualquier componente** del proyecto.

## 2. Punto de partida (revisión de lo existente)

| Entrega | Estado | Lo que aporta al Final Delivery |
|---|---|---|
| D1 — Requirements & Workload | Completa | 10 UC, FR-01–FR-12, NFR-01–NFR-19, 21.7 M / 51.6 M req/h, 75 000 órdenes/h, SLA 99.9 % (43.8 min/mes), RPO 0 |
| D2 — Software Architecture | Completa | 15 servicios (S-01–S-15), datos políglotas, C1–C12 síncronas, E1–E9/Q1–Q2 asíncronas, ADR-01–ADR-10 |
| D3 — Cloud Architecture | Completa | 4 regiones activo-activo, Fargate 118/164 (818/2 060 a 20×), $64 801 → $1 105 834/mes |
| D4 — Prototype & Resilience | Completa (falta evidencia AWS real) | Slice API GW → Lambda → RDS + outbox → SQS → worker → DynamoDB; 10 tests; drills A/B/C; ADR-11–ADR-18; $67 437 → $1 121 644/mes |
| Prototipo | Funcional y ejecutado | **10/10 tests pasan** (2026-12-03, tras el cambio F9) · campaña completa ejecutada en el emulador **Floci** (2 762 órdenes, 0 perdidas, 0 duplicadas) |

Hallazgos de la revisión que se corrigen en esta carpeta:

1. **Error en D4 §8.1:** la fila *Compute (ECS Fargate)* decía $6 341 / $54 988, pero el modelo (`cost_model_final.csv`, `final_model.py`) da **$6 395 / $56 554** (= 4 872 + 1 523 y 49 740 + 6 814). Los totales ($67 437 / $1 121 644) sí eran correctos. Se corrigió en `delivery_4/src/group2_delivery4.md` y en todos los documentos finales.
2. Faltaba un documento **integral y autocontenido** (D4 describe sobre todo los *cambios*; el informe final integra D1–D4 en una sola arquitectura final con trazabilidad completa).
3. No existían **paper, póster ni presentación** (30 % de la nota del Periodo III).
4. La evidencia de AWS Academy (`delivery_4/evidence/00–05*.md` y capturas) **solo puede generarla el equipo** en su Learner Lab. Mientras tanto, la campaña se ejecutó en **Floci** (emulador de AWS) con el mismo Terraform; esa evidencia está en `delivery_4/evidence/floci/` y es la que citan los informes, siempre rotulada como emulador.

## 3. Estructura de la carpeta

```
group2_final_delivery/
├── PLAN_FINAL_DELIVERY.md            ← este plan
├── README.md                         ← README raíz del repositorio final (inglés)
├── final_delivery/
│   ├── group2_final_delivery.pdf     ← Final Integrated Project Report
│   ├── group2_paper.pdf              ← paper IEEE (plantilla del curso)
│   ├── group2_poster.pdf             ← póster A0
│   ├── group2_presentation.pdf       ← diapositivas de la sustentación
│   ├── src/                          ← fuentes: report/ (Markdown), paper/ poster/ presentation/ (LaTeX)
│   ├── diagrams/                     ← diagramas nuevos (arco del proyecto, arquitectura final, trazabilidad)
│   ├── traceability/                 ← matriz de trazabilidad completa (CSV)
│   └── defense/                      ← guía de defensa individual (español, uso interno)
├── delivery_1/ … delivery_4/         ← entregas anteriores (D4 corregido)
├── prototype/                        ← vertical slice: infrastructure/ src/ client/ chaos/ tests/ setup.sh …
├── tools/                            ← build.mjs (informes) + build_latex.sh (paper, póster, slides)
└── .github/workflows/prototype-ci.yml
```

## 4. Plan de trabajo por fases

### Fase 0 — Consolidación (hecha)
- Copiar el layout final (`delivery_N/`, `prototype/`, CI instalado) desde `group2_delivery4/`.
- Re-ejecutar los tests del prototipo y el modelo de costos; detectar y corregir inconsistencias (hallazgo 1).

### Fase 1 — Informe final integral (hecho; actualizar tras la Fase 4)
`final_delivery/src/report/group2_final_delivery.md` → PDF con `tools/build.mjs`. Contenido:
1. Executive summary del arco completo (requisitos → prototipo validado).
2. Problema, alcance, requisitos y modelo de carga (D1 condensado).
3. Arquitectura de software **final** (D2 + revisiones D4): 15 servicios, datos, comunicación, contrato de reintentos.
4. Registro único de decisiones **ADR-01 – ADR-18**.
5. Arquitectura cloud **final** (D3 + D4): regiones, celda regional v2, cómputo, red, datos, mensajería, operación, seguridad.
6. Prototipo e evidencia (incluye automáticamente `delivery_4/evidence/`).
7. Resiliencia A/B/C (las cinco dimensiones) y presupuesto de error.
8. Análisis cuantitativo final y costos finales (corregidos).
9. **Matriz de trazabilidad extremo a extremo** FR/NFR → servicio → ADR → AWS → prueba/evidencia.
10. Evolución D1→D4, lecciones aprendidas, limitaciones, trabajo futuro, conclusiones.

### Fase 2 — Paper IEEE (hecho)
`final_delivery/src/paper/group2_paper.tex` sobre la plantilla `PaperTemplate.zip` (IEEEtran, conference). Estructura de la plantilla: Abstract (3 frases: contexto, problema + solución, resultados), Introduction, Methods and Materials, Results & Discussion, Conclusions, References (BibTeX).

### Fase 3 — Póster y presentación (hecho)
- Póster A0 vertical (`tikzposter`): problema, carga, arquitectura, prototipo, resiliencia, resultados, costos, conclusiones.
- Presentación Beamer 16:9, ~15 min, 18 diapositivas, con guion por diapositiva y reparto sugerido entre los 5 integrantes.

### Fase 3b — Evidencia en el emulador Floci (HECHA, 2026-12-03)
`docker compose -f prototype/floci/docker-compose.yml up -d` → `cd prototype && ./floci/run_floci.sh`. Resultados: demo completo; carga 300 req sin errores (p95 207 ms); A 22/22, B 2/2, C 353/353 recuperados; 0 órdenes perdidas y 0 intents duplicados. Generó los hallazgos F9–F11 (ruteo de eventos, dimensionamiento de consumidores y timeouts, alarma basada en logs), que cambiaron `handlers.py`, los tests y el Terraform, y se actualizaron D4, el informe final, el paper, el póster, las diapositivas, el guion y la guía de defensa.

### Fase 4 — Evidencia real en AWS Academy (OPCIONAL / recomendada — equipo)
El enunciado pide un *AWS Academy prototype*: si hay acceso al Learner Lab, correr `run_all.sh` y, para que los informes muestren esa corrida, cambiar en `delivery_4/src/group2_delivery4.md` y en el informe final los `INCLUDE ../evidence/floci/…` por `../evidence/…` (o añadirlos junto a los de Floci).
Tiempo estimado: 1 sesión de Learner Lab (≈ 45–60 min de ejecución + capturas). Costo ≈ $0.05/h.

1. Iniciar el Learner Lab (us-east-1) y abrir AWS CloudShell.
2. Subir el repositorio (o `git clone` tras el push) y ejecutar:
   ```sh
   cd prototype
   ./run_all.sh            # setup → demo → load test → drills A/B/C → evidence_bundle.zip → teardown
   ```
3. Descargar `evidence_bundle.zip` y descomprimirlo en `delivery_4/evidence/`.
4. Tomar **capturas PNG** y guardarlas en `delivery_4/evidence/screenshots/` (nombres con prefijo numérico):
   `01_api_gateway_routes.png`, `02_lambda_functions.png`, `03_rds_instance.png`, `04_sqs_queues_dlq.png`,
   `05_dynamodb_items.png`, `06_cloudwatch_dashboard.png`, `07_cloudwatch_alarms.png`, `08_demo_flow_terminal.png`,
   `09_scenario_c_probe.png`.
5. Reconstruir los PDF (Fase 5). La evidencia se inserta sola en D4 y en el informe final (`<!-- INCLUDE -->`, `<!-- GALLERY -->`).
6. Opcional pero recomendado: copiar 2–3 cifras medidas (p50/p95 del load test, ventana de caída observada por el probe en C) a la diapositiva 13 (`src/presentation`) y a la sección III-B del paper (`src/paper`), y recompilar con `bash tools/build_latex.sh`.

### Fase 5 — Build y publicación (equipo, 30 min)
La carpeta `group2_final_delivery/` es el **repositorio final completo**. Para publicarla como raíz del repo (PowerShell, dentro de `Doordash-cloud_computing`):
```powershell
.\group2_final_delivery\tools\promote_to_repo_root.ps1          # simulación: muestra qué hará
.\group2_final_delivery\tools\promote_to_repo_root.ps1 -Apply   # Delivery_N → delivery_N, copia todo a la raíz, commit
git push                                                          # para clonar en CloudShell (Fase 4)
# … Fase 4 en el Learner Lab …
.\tools\finalize_repo.ps1 -Evidence "$HOME\Downloads\evidence_bundle.zip"
# … capturas PNG en delivery_4\evidence\screenshots …
.\tools\finalize_repo.ps1 -Release -Push   # reconstruye D3, D4 y el informe final; commit; tag v1.0-final; push
```
El build de los informes necesita Node.js 18+ y Edge o Chrome (`cd tools && npm install && npm run build -- delivery_4 final`).
El paper, el póster y las diapositivas **ya están compilados**; solo hay que recompilarlos si cambian cifras
(`bash tools/build_latex.sh`, que requiere TeX Live o MiKTeX con IEEEtran, tikzposter y qrcode; también se puede usar Overleaf subiendo `final_delivery/src/<doc>/` y `src/paper/figures/`).

Entregar en la plataforma: `final_delivery/group2_final_delivery.pdf`, `group2_paper.pdf`, `group2_poster.pdf`, `group2_presentation.pdf`, `delivery_4/group2_delivery4.pdf` y el link del repositorio con el tag `v1.0-final`.

### Fase 6 — Preparación de la sustentación (equipo, 2 ensayos)
- Leer `final_delivery/defense/guia_defensa_individual.md` (60+ preguntas con respuesta y dónde está la evidencia).
- Ensayo 1: presentación completa cronometrada (15 min) con el reparto de la §6.
- Ensayo 2: "rueda de preguntas cruzadas": cada integrante responde preguntas de una sección que **no** presentó.

## 5. Checklist de entrega

| # | Ítem | Estado |
|---|---|---|
| 1 | `delivery_1/` – `delivery_4/` completos y organizados | Listo |
| 2 | `prototype/` con `infrastructure/`, `setup.sh`, `src/`, `client/`, `README.md` | Listo |
| 3 | Tests del prototipo pasan (10/10) y CI en `.github/workflows/` | Listo |
| 4 | Informe final integral `group2_final_delivery.pdf` | Listo (regenerar tras evidencia) |
| 5 | Paper IEEE `group2_paper.pdf` | Listo |
| 6 | Póster `group2_poster.pdf` | Listo |
| 7 | Presentación `group2_presentation.pdf` + guion | Listo |
| 8 | Evidencia de la campaña (`00_deployment.md` … `06_load_test_after_f9.md`) | **Listo en Floci** (`evidence/floci/`); AWS Academy opcional (Fase 4) |
| 9 | Capturas de consola en `delivery_4/evidence/screenshots/` | Solo aplica a una corrida en AWS (Fase 4) |
| 10 | PDFs reconstruidos con la evidencia | Listo (evidencia Floci) |
| 11 | README raíz actualizado con resumen e instrucciones | Listo |
| 12 | Commit final + tag `v1.0-final` + link del repo en la plataforma | **Pendiente (Fase 5)** |
| 13 | Dos ensayos de la sustentación | **Pendiente (Fase 6)** |

## 6. Reparto sugerido para la sustentación (ajustable)

Todos deben dominar todo (el profesor pregunta individualmente), pero cada uno lidera un bloque:

| Integrante | Bloque que presenta | Diapositivas |
|---|---|---|
| Daniel Felipe Barrera Suárez | Problema, requisitos y modelo de carga (D1) | 1–4 |
| Jaider Camilo Carvajal Marín | Arquitectura de software y ADR (D2) | 5–7 |
| Nelson David Posso Suárez | Arquitectura cloud, crecimiento 20× y costos (D3) | 8–10, 16 |
| Edward Julián García Gaitán | Prototipo y evidencia en AWS Academy | 11–13 |
| Julián David Cabrera Barragán | Resiliencia A/B/C, análisis final, lecciones y conclusiones | 14–15, 17–18 |

## 7. Riesgos y mitigación

| Riesgo | Mitigación |
|---|---|
| Learner Lab expira a mitad de `run_all.sh` | Los pasos son idempotentes; re-ejecutar `./setup.sh` y luego los scripts individuales (ver `prototype/README.md`) |
| RDS Multi-AZ bloqueado en el lab | Ya contemplado: variable `db_multi_az`; el drill B documenta la diferencia (hallazgo F7) |
| No hay tiempo para capturas | Los bloques `INCLUDE` de evidencia en texto bastan para "screenshots or terminal output" del enunciado |
| Preguntas sobre cifras del modelo | Todas salen de `delivery_4/cost/final_model.py` (se ejecuta con Python estándar) y de los CSV |
| Olvidar cerrar recursos | `run_all.sh` termina con `teardown.sh`; verificar en la consola que no queden RDS ni endpoints |
