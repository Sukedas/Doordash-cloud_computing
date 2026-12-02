#!/usr/bin/env bash
# Scenario A — one application instance fails (Delivery 4, resilience analysis).
#   A1  S-06 API instance crashes after commit / hangs until timeout   (synchronous path)
#   A2  S-08 worker instance keeps failing -> retries -> DLQ -> redrive (asynchronous path)
#   A3  S-08 worker unavailable (concurrency 0) -> backlog -> drain     (asynchronous path)
# Output: delivery_4/evidence/03_scenario_a.md
source "$(dirname "$0")/lib.sh"
TIMELINE="$EVIDENCE/.scenario_a_timeline.txt"; : > "$TIMELINE"
API_FN="$(tf 'o["functions"]["order-api"]')"
WORKER_FN="$(tf 'o["functions"]["merchant-worker"]')"
Q="$(tf 'o["queues"]["merchant_orders"]')"
DLQ="$(tf 'o["queues"]["merchant_orders_dlq"]')"
DLQ_ARN="$(tf 'o["queue_arns"]["merchant_orders_dlq"]')"

# ---------------------------------------------------------------- A1: API instance failure
log "A1 start: probe 120 s; at t+20 s inject crash_after_commit (30 %) and hang (10 %) for 60 s"
( "$PY" "$PROTO/client/probe.py" --label scenario_a1 --duration 120 --interval 0.5 > "$EVIDENCE/.scenario_a1.log" 2>&1 ) &
PROBE=$!
sleep 20
lambda_set_env "$API_FN" CHAOS_MODE=crash_after_commit CHAOS_RATE=0.3
log "A1 chaos ON: crash_after_commit rate 0.3"
sleep 30
lambda_set_env "$API_FN" CHAOS_MODE=hang CHAOS_RATE=0.1
log "A1 chaos switched: hang rate 0.1 (instance unresponsive until the 10 s Lambda timeout)"
sleep 30
lambda_set_env "$API_FN" CHAOS_MODE=none CHAOS_RATE=0
log "A1 chaos OFF"
wait $PROBE || true
log "A1 outbox after recovery: $(admin '{"action":"stats"}')"
sleep 70   # one relay cycle
log "A1 outbox after one relay cycle: $(admin '{"action":"stats"}')"

# --------------------------------------------------------- A2: poison/failing worker -> DLQ
log "A2 start: worker fails every message (WORKER_FAIL_RATE=1)"
lambda_set_env "$WORKER_FN" WORKER_FAIL_RATE=1
( "$PY" "$PROTO/client/probe.py" --label scenario_a2 --duration 10 --interval 1 > "$EVIDENCE/.scenario_a2.log" 2>&1 ) || true
for i in $(seq 1 24); do
  read -r vis inflight <<<"$(queue_depth "$Q")"; read -r dvis dinf <<<"$(queue_depth "$DLQ")"
  log "A2 t+$((i*10))s queue visible=$vis inflight=$inflight | DLQ=$dvis"
  [ "${dvis:-0}" -ge 10 ] && break
  sleep 10
done
lambda_set_env "$WORKER_FN" WORKER_FAIL_RATE=0
log "A2 worker fixed; redriving DLQ -> source queue"
aws sqs start-message-move-task --source-arn "$DLQ_ARN" --query TaskHandle --output text | tee -a "$TIMELINE"
for i in $(seq 1 18); do
  read -r dvis dinf <<<"$(queue_depth "$DLQ")"; read -r vis inflight <<<"$(queue_depth "$Q")"
  log "A2 redrive t+$((i*10))s DLQ=$dvis queue=$vis/$inflight"
  [ "${dvis:-0}" -eq 0 ] && [ "${vis:-0}" -eq 0 ] && [ "${inflight:-0}" -eq 0 ] && break
  sleep 10
done
log "A2 stats: $(admin '{"action":"stats"}')"

# ------------------------------------------------------ A3: worker unavailable -> backlog
log "A3 start: worker concurrency = 0 (no instance can run)"
aws lambda put-function-concurrency --function-name "$WORKER_FN" --reserved-concurrent-executions 0 >/dev/null
( "$PY" "$PROTO/client/probe.py" --label scenario_a3 --duration 30 --interval 1 > "$EVIDENCE/.scenario_a3.log" 2>&1 ) || true
read -r vis inflight <<<"$(queue_depth "$Q")"; log "A3 backlog while worker down: visible=$vis inflight=$inflight"
sleep 30
aws lambda delete-function-concurrency --function-name "$WORKER_FN"
log "A3 worker restored"
START=$(date +%s)
for i in $(seq 1 30); do
  read -r vis inflight <<<"$(queue_depth "$Q")"
  log "A3 drain t+$(( $(date +%s) - START ))s visible=$vis inflight=$inflight"
  [ "${vis:-0}" -eq 0 ] && [ "${inflight:-0}" -eq 0 ] && break
  sleep 5
done
sleep 15
log "A3 stats: $(admin '{"action":"stats"}')"
log "Alarm states:"; alarm_states | tee -a "$TIMELINE"

{
  echo "#### Evidence 3 — Scenario A drills (instance failure)"
  echo
  echo "_Captured $(date -u '+%Y-%m-%d %H:%M UTC')._"
  echo
  echo "**A1 — S-06 API instance crashes after commit (30 %) then hangs (10 %) for 60 s of a 120 s probe**"
  echo
  cat "$EVIDENCE/scenario_a1_probe.md" 2>/dev/null || echo "_probe output missing_"
  echo
  echo "**A2/A3 — worker failure, DLQ redrive and backlog drain (timeline)**"
  echo
  echo '```text'
  cat "$TIMELINE"
  echo '```'
} > "$EVIDENCE/03_scenario_a.md"
echo "Evidence written to $EVIDENCE/03_scenario_a.md"
