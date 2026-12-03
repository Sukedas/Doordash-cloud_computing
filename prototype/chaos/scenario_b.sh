#!/usr/bin/env bash
# Scenario B — one Availability Zone becomes unavailable (evacuation drill).
# Learner Lab cannot power off an AZ (and AWS FIS is not part of the lab), so the drill
# reproduces the *effects* the architecture must survive:
#   1. compute leaves the failed AZ: every in-VPC function is re-pointed to the surviving AZ subnet;
#   2. the database leaves the failed AZ: Multi-AZ -> reboot with forced failover;
#      Single-AZ (lab default) -> reboot, i.e. the outage a single-AZ database would suffer
#      (a real AZ loss would be worse: restore from PITR, see the report).
# The "failed" AZ is the one hosting the RDS primary (worst case).
# On Floci (AWS_ENDPOINT_URL set) the reboot restarts the container behind the RDS instance; subnet moves
# are API-level only (Floci has no physical AZs).
# Output: delivery_4/evidence/04_scenario_b.md
source "$(dirname "$0")/lib.sh"
TIMELINE="$EVIDENCE/.scenario_b_timeline.txt"; : > "$TIMELINE"

read -r DB_STATE DB_AZ DB_AZ2 MULTI <<<"$(db_status)"
SURVIVOR_AZ="$(tf '[az for az in o["app_subnets"] if az != "'"$DB_AZ"'"][0]')"
SURVIVOR_SUBNET="$(tf 'o["app_subnets"]["'"$SURVIVOR_AZ"'"]')"
ALL_SUBNETS="$(tf '",".join(o["app_subnets"].values())')"
IN_VPC="order-api order-events outbox-relay order-admin"
log "Failed AZ = $DB_AZ (RDS primary, MultiAZ=$MULTI, standby=$DB_AZ2); surviving AZ = $SURVIVOR_AZ"

( "$PY" "$PROTO/client/probe.py" --label scenario_b --duration 420 --interval 0.5 > "$EVIDENCE/.scenario_b.log" 2>&1 ) &
PROBE=$!
sleep 20

log "Step 1: evacuate compute from $DB_AZ"
for f in $IN_VPC; do lambda_set_subnets "$(tf 'o["functions"]["'"$f"'"]')" "$SURVIVOR_SUBNET"; done
for f in $IN_VPC; do aws lambda wait function-updated --function-name "$(tf 'o["functions"]["'"$f"'"]')"; done
log "Step 1 done: all in-VPC functions run only in $SURVIVOR_AZ"
emulated && log "  (Floci: subnet placement is recorded by the Lambda API but has no network effect; the step checks that the re-configuration itself does not interrupt traffic)"
sleep 20

if [ "$MULTI" = "True" ]; then
  log "Step 2: RDS Multi-AZ forced failover (primary leaves $DB_AZ)"
  aws rds reboot-db-instance --db-instance-identifier "$(tf 'o["db_instance_id"]')" --force-failover >/dev/null
else
  log "Step 2: Single-AZ RDS — reboot to reproduce the outage of the database in the failed AZ"
  aws rds reboot-db-instance --db-instance-identifier "$(tf 'o["db_instance_id"]')" >/dev/null
fi
START=$(date +%s)
while true; do
  S="$(db_status)"; log "  RDS: $S"
  case "$S" in available*) break;; esac
  sleep 5
done
log "RDS available again after $(( $(date +%s) - START )) s (control-plane view)"
aws rds describe-events --source-type db-instance --source-identifier "$(tf 'o["db_instance_id"]')" \
  --duration 20 --query 'Events[].[Date,Message]' --output text | tee -a "$TIMELINE"

wait $PROBE || true
log "Step 3: AZ recovered -> rebalance functions across both AZs"
for f in $IN_VPC; do lambda_set_subnets "$(tf 'o["functions"]["'"$f"'"]')" "$ALL_SUBNETS"; done
log "Final RDS placement: $(db_status)"
log "Stats: $(admin '{"action":"stats"}')"

{
  echo "#### Evidence 4 — Scenario B drill (AZ evacuation)"
  echo
  echo "_Captured $(date -u '+%Y-%m-%d %H:%M UTC')._"
  echo
  cat "$EVIDENCE/scenario_b_probe.md" 2>/dev/null || echo "_probe output missing_"
  echo
  echo '```text'
  cat "$TIMELINE"
  echo '```'
} > "$EVIDENCE/04_scenario_b.md"
echo "Evidence written to $EVIDENCE/04_scenario_b.md"
