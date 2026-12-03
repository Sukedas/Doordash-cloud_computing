#!/usr/bin/env bash
# Shared helpers for the resilience drills. Source it; do not run it.
set -euo pipefail

CHAOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROTO="$(cd "$CHAOS_DIR/.." && pwd)"
REPO="$(cd "$PROTO/.." && pwd)"
PY="$(command -v python3 || command -v python)"
OUT_JSON="$PROTO/client/outputs.json"
[ -f "$OUT_JSON" ] || { echo "client/outputs.json missing: run ./setup.sh first" >&2; exit 1; }
# Git Bash on Windows: hand native Python a Windows path.
command -v cygpath >/dev/null 2>&1 && OUT_JSON="$(cygpath -m "$OUT_JSON")"
export AWS_REGION="${AWS_REGION:-$("$PY" -c "import json;print(json.load(open('$OUT_JSON'))['region']['value'])")}"
export AWS_DEFAULT_REGION="$AWS_REGION"

D4_DIR="$(ls -d "$REPO"/[Dd]elivery_4 2>/dev/null | head -1 || true)"
EVIDENCE="${EVIDENCE_DIR:-${D4_DIR:-$REPO/delivery_4}/evidence}"
mkdir -p "$EVIDENCE"

# tf <python expression on the outputs dict `o`>, e.g. tf 'o["functions"]["order-api"]'
tf() { "$PY" -c "import json;o={k:v['value'] for k,v in json.load(open('$OUT_JSON')).items()};print($1)"; }

ts()  { date -u +%H:%M:%S; }
log() { printf '[%s] %s\n' "$(ts)" "$*" | tee -a "$TIMELINE"; }

# Merge KEY=VALUE pairs into a Lambda function's environment (update-function-configuration replaces it).
lambda_set_env() {
  local fn="$1"; shift
  local current; current="$(aws lambda get-function-configuration --function-name "$fn" --query 'Environment.Variables' --output json)"
  local merged; merged="$("$PY" - "$current" "$@" <<'EOF'
import json, sys
env = json.loads(sys.argv[1]) or {}
for pair in sys.argv[2:]:
    k, v = pair.split("=", 1)
    env[k] = v
print(json.dumps({"Variables": env}))
EOF
)"
  aws lambda update-function-configuration --function-name "$fn" --environment "$merged" --query 'LastUpdateStatus' --output text >/dev/null
  aws lambda wait function-updated --function-name "$fn"
}

lambda_set_subnets() {   # lambda_set_subnets <function> <subnet,subnet>
  aws lambda update-function-configuration --function-name "$1" \
    --vpc-config "SubnetIds=$2,SecurityGroupIds=$(tf 'o["lambda_security_group"]')" --query 'LastUpdateStatus' --output text >/dev/null
}

queue_depth() {           # queue_depth <url>  -> "visible inflight"
  aws sqs get-queue-attributes --queue-url "$1" \
    --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
    --query '[Attributes.ApproximateNumberOfMessages, Attributes.ApproximateNumberOfMessagesNotVisible]' --output text
}

admin() {                 # admin '{"action":"stats"}'
  local fn; fn="$(tf 'o["functions"]["order-admin"]')"
  aws lambda invoke --function-name "$fn" --cli-binary-format raw-in-base64-out --payload "$1" /tmp/dd-admin.json >/dev/null
  cat /tmp/dd-admin.json
}

db_status() {
  aws rds describe-db-instances --db-instance-identifier "$(tf 'o["db_instance_id"]')" \
    --query 'DBInstances[0].[DBInstanceStatus,AvailabilityZone,SecondaryAvailabilityZone,MultiAZ]' --output text
}

alarm_states() {
  aws cloudwatch describe-alarms --alarm-name-prefix dd-proto \
    --query 'MetricAlarms[].[AlarmName,StateValue,StateUpdatedTimestamp]' --output text
}

# ---------------------------------------------------------------- Floci (local AWS emulator) support
# AWS_ENDPOINT_URL set => the slice runs on Floci (prototype/floci/README.md). Floci emulates the AWS APIs
# but not the physical layer: there are no real AZs or security-group packet filtering, so the drills that
# depend on them reproduce the same *effect* on the container that backs the RDS instance instead.
emulated() { [ -n "${AWS_ENDPOINT_URL:-}" ]; }
rds_container() {         # Docker container that backs the emulated RDS instance
  docker ps -a --format '{{.Names}}' | grep -m1 -- '-rds-db-' || true
}
