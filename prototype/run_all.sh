#!/usr/bin/env bash
# Runs the whole Delivery 4 evidence campaign in one go (≈ 45-60 minutes):
#   setup -> demo -> load test -> collect evidence -> Scenario A -> B -> C -> collect again -> teardown
# and packs delivery_4/evidence into evidence_bundle.zip (download it if you ran this in CloudShell
# or in the Learner Lab terminal, and unzip it into delivery_4/evidence/ of your local repository).
#
#   ./run_all.sh               full run, destroys the resources at the end
#   ./run_all.sh --keep        keep the resources (remember ./teardown.sh!)
#   ./run_all.sh --skip-setup  reuse an existing deployment (client/outputs.json present)
#
# Tip for CloudShell (sessions stop after a while without keyboard input):
#   nohup ./run_all.sh > run_all.log 2>&1 &   then   tail -f run_all.log
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"
PY="$(command -v python3 || command -v python)"
KEEP=0; SKIP_SETUP=0; HOLD="${HOLD:-180}"
for a in "$@"; do
  case "$a" in --keep) KEEP=1;; --skip-setup) SKIP_SETUP=1;; esac
done

step() { printf '\n\033[1;35m######## %s — %s\033[0m\n' "$(date -u +%H:%M:%S)" "$*"; }
FAILED=()
run() {  # run <label> <command...>; keeps going on failure so teardown always happens
  local label="$1"; shift
  step "$label"
  if "$@"; then echo "OK: $label"; else echo "FAILED: $label (continuing)"; FAILED+=("$label"); fi
}

chmod +x setup.sh teardown.sh chaos/*.sh 2>/dev/null || true

if [ "$SKIP_SETUP" -eq 0 ]; then
  step "1/9 setup.sh"
  ./setup.sh || { echo "setup.sh failed: fix the error above and re-run (nothing else was executed)"; exit 1; }
fi

run "2/9 demo_flow.py"          "$PY" client/demo_flow.py
run "3/9 load_test.py"          "$PY" client/load_test.py --requests 300 --concurrency 8
run "4/9 collect_evidence.sh"   ./chaos/collect_evidence.sh
run "5/9 scenario_a.sh"         ./chaos/scenario_a.sh
run "6/9 scenario_b.sh"         ./chaos/scenario_b.sh
run "7/9 scenario_c.sh"         ./chaos/scenario_c.sh --hold "$HOLD"
run "8/9 collect_evidence.sh"   ./chaos/collect_evidence.sh

D4_DIR="$(ls -d "$HERE"/../[Dd]elivery_4 2>/dev/null | head -1 || true)"
EVID="${D4_DIR:-$HERE/../delivery_4}/evidence"
step "Packing $EVID -> $HERE/evidence_bundle.zip"
(cd "$EVID" && "$PY" - <<'EOF'
import os, zipfile
with zipfile.ZipFile("evidence_bundle.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk("."):
        for f in files:
            if f != "evidence_bundle.zip":
                z.write(os.path.join(root, f))
print("zip ok")
EOF
) && mv -f "$EVID/evidence_bundle.zip" "$HERE/evidence_bundle.zip"

if [ "$KEEP" -eq 0 ]; then
  run "9/9 teardown.sh" ./teardown.sh
else
  step "9/9 resources kept — run ./teardown.sh when you finish"
fi

step "Summary"
ls -1 "$EVID"
if [ "${#FAILED[@]}" -gt 0 ]; then
  printf 'Steps that failed: %s\n' "${FAILED[*]}"
  echo "Re-run only those steps with: ./run_all.sh --skip-setup --keep  (or run the single script)."
else
  echo "All steps succeeded. Evidence: $EVID  |  bundle: $HERE/evidence_bundle.zip"
fi
