#!/usr/bin/env bash
# Scenario C — the database becomes temporarily unavailable (2-5 minutes in the assignment).
# Reboots the RDS instance (forced failover when Multi-AZ) while a probe keeps placing orders,
# then verifies: writes were rejected with 503 (never silently lost), clients recovered with
# the same Idempotency-Key, async consumers caught up and the outbox drained.
# Optional: --hold 180 keeps the database unreachable for N extra seconds by revoking the
# PostgreSQL ingress rule (network partition), to cover the full 2-5 minute window.
# On Floci (AWS_ENDPOINT_URL set) the partition freezes the container behind the RDS instance instead.
# Output: delivery_4/evidence/05_scenario_c.md
source "$(dirname "$0")/lib.sh"
TIMELINE="$EVIDENCE/.scenario_c_timeline.txt"; : > "$TIMELINE"
HOLD=0; [ "${1:-}" = "--hold" ] && HOLD="${2:-180}"
DB_ID="$(tf 'o["db_instance_id"]')"
INBOX="$(tf 'o["queues"]["order_inbox"]')"
read -r _ DB_AZ _ MULTI <<<"$(db_status)"
DURATION=$(( 330 + HOLD ))

log "Probe ${DURATION}s; DB=$DB_ID MultiAZ=$MULTI hold=${HOLD}s"
( "$PY" "$PROTO/client/probe.py" --label scenario_c --duration "$DURATION" --interval 0.5 > "$EVIDENCE/.scenario_c.log" 2>&1 ) &
PROBE=$!
sleep 30

if emulated; then
  # Floci: security groups are not enforced, so the partition is reproduced by freezing the container
  # that backs the RDS instance (docker pause): TCP connects hang exactly like a blackholed network path.
  DB_CTR="$(rds_container)"; [ -n "$DB_CTR" ] || { echo "RDS container not found" >&2; exit 1; }
fi
DB_SG="$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" --query 'DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId' --output text)"
PERM="$("$PY" -c "import json;print(json.dumps([{'IpProtocol':'tcp','FromPort':5432,'ToPort':5432,'UserIdGroupPairs':[{'GroupId':'$(tf 'o["lambda_security_group"]')'}]}]))")"
if [ "$HOLD" -gt 0 ]; then
  # Security groups are stateful: revoking the rule blocks NEW connections only. The reboot
  # below drops the existing ones, so S-06 stays partitioned from the database for HOLD seconds.
  if emulated; then
    log "Network partition (Floci): docker pause $DB_CTR for ${HOLD}s"
  else
    log "Network partition: revoke 5432 ingress from the app SG for ${HOLD}s"
    aws ec2 revoke-security-group-ingress --group-id "$DB_SG" --ip-permissions "$PERM" >/dev/null
  fi
  PART_START=$(date +%s)
fi

if [ "$MULTI" = "True" ]; then
  log "reboot-db-instance --force-failover (primary in $DB_AZ)"
  aws rds reboot-db-instance --db-instance-identifier "$DB_ID" --force-failover >/dev/null
else
  log "reboot-db-instance (Single-AZ: the instance is down until it restarts)"
  aws rds reboot-db-instance --db-instance-identifier "$DB_ID" >/dev/null
fi
START=$(date +%s)
while true; do
  S="$(db_status)"; read -r vis inflight <<<"$(queue_depth "$INBOX")"
  log "  RDS: $S | inbox visible=$vis inflight=$inflight"
  case "$S" in available*) break;; esac
  sleep 5
done
log "RDS reports available after $(( $(date +%s) - START )) s"
if [ "$HOLD" -gt 0 ]; then
  if emulated; then
    # pause after the reboot so the restarted engine is the one frozen (a reboot would undo a pause)
    DB_CTR="$(rds_container)"   # the reboot may have recreated it
    docker pause "$DB_CTR" >/dev/null; log "  $DB_CTR paused (database unreachable)"
  fi
  REMAIN=$(( HOLD - ($(date +%s) - PART_START) )); [ "$REMAIN" -gt 0 ] && sleep "$REMAIN"
  if emulated; then
    docker unpause "$DB_CTR" >/dev/null
  else
    aws ec2 authorize-security-group-ingress --group-id "$DB_SG" --ip-permissions "$PERM" >/dev/null
  fi
  log "Network partition healed after ${HOLD}s"
fi
aws rds describe-events --source-type db-instance --source-identifier "$DB_ID" --duration 20 \
  --query 'Events[].[Date,Message]' --output text | tee -a "$TIMELINE"

wait $PROBE || true
sleep 70
read -r vis inflight <<<"$(queue_depth "$INBOX")"
log "After recovery: inbox visible=$vis inflight=$inflight; stats=$(admin '{"action":"stats"}')"
log "Alarm states:"; alarm_states | tee -a "$TIMELINE"

{
  echo "#### Evidence 5 — Scenario C drill (database unavailable)"
  echo
  echo "_Captured $(date -u '+%Y-%m-%d %H:%M UTC'); MultiAZ=$MULTI; extra partition hold ${HOLD}s._"
  echo
  cat "$EVIDENCE/scenario_c_probe.md" 2>/dev/null || echo "_probe output missing_"
  echo
  echo '```text'
  cat "$TIMELINE"
  echo '```'
} > "$EVIDENCE/05_scenario_c.md"
echo "Evidence written to $EVIDENCE/05_scenario_c.md"
