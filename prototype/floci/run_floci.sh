#!/usr/bin/env bash
# Runs the Delivery 4 evidence campaign on Floci (local AWS emulator) instead of AWS Academy.
#   docker compose -f prototype/floci/docker-compose.yml up -d     # 1. start Floci (once)
#   ./floci/run_floci.sh                                           # 2. deploy + demo + load + drills
#   ./floci/run_floci.sh --skip-setup                              #    reuse the current deployment
# Evidence goes to delivery_4/evidence/floci/ so it is never mixed with AWS Academy evidence.
# Needs: Docker, AWS CLI v2, Terraform >= 1.5 (or OpenTofu), Python 3.10+. Git Bash works on Windows.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$HERE"
export AWS_ENDPOINT_URL="${AWS_ENDPOINT_URL:-http://localhost:4566}"
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1
D4_DIR="$(ls -d "$HERE"/../[Dd]elivery_4 2>/dev/null | head -1)"
export EVIDENCE_DIR="${EVIDENCE_DIR:-${D4_DIR:-$HERE/../delivery_4}/evidence/floci}"
PY="$(command -v python3 || command -v python)"
HOLD="${HOLD:-180}"

curl -fsS "$AWS_ENDPOINT_URL/_floci/health" >/dev/null 2>&1 || curl -fsS "$AWS_ENDPOINT_URL/health" >/dev/null \
  || { echo "Floci is not answering on $AWS_ENDPOINT_URL: docker compose -f floci/docker-compose.yml up -d"; exit 1; }

if [ "${1:-}" != "--skip-setup" ]; then
  ./setup.sh || exit 1          # setup.sh switches to Floci mode because AWS_ENDPOINT_URL is set
fi
step() { printf '\n\033[1;35m######## %s — %s\033[0m\n' "$(date -u +%H:%M:%S)" "$*"; }
step "demo";      "$PY" client/demo_flow.py
step "load";      "$PY" client/load_test.py --requests 300 --concurrency 8
step "resources"; ./chaos/collect_evidence.sh
step "A";         ./chaos/scenario_a.sh
step "B";         ./chaos/scenario_b.sh
step "C";         ./chaos/scenario_c.sh --hold "$HOLD"
step "final";     ./chaos/collect_evidence.sh
echo "Evidence in $EVIDENCE_DIR (destroy with ./teardown.sh, or just stop the floci container)."
