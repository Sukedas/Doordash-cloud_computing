#!/usr/bin/env bash
# Destroys every resource of the vertical slice (RDS keeps billing the lab budget otherwise).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
PY="$(command -v python3 || command -v python)"
# AWS CloudShell keeps only 1 GB in $HOME; the AWS provider is several hundred MB, so keep
# Terraform's working data in /tmp there (teardown.sh re-initialises it if the session restarted).
if [ "${AWS_EXECUTION_ENV:-}" = "CloudShell" ] || [ "$(id -un 2>/dev/null)" = "cloudshell-user" ]; then
  export TF_DATA_DIR="${TF_DATA_DIR:-/tmp/dd-proto-terraform}"
fi
if [ -f "$HERE/client/outputs.json" ]; then   # destroy in the Region that setup.sh used
  REGION="$(cd "$HERE/client" && "$PY" -c 'import json;print(json.load(open("outputs.json"))["region"]["value"])')"
fi
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"
cd "$HERE/infrastructure"
[ -d "$HERE/build/order_service" ] || { echo "build/ missing: run ./setup.sh --plan first to rebuild packages"; exit 1; }
export PATH="$HOME/bin:$PATH"
TF="$(command -v terraform || command -v tofu)"
TF_VARS=(-var "region=$REGION" -var "build_dir=$HERE/build")
# Floci mode (AWS_ENDPOINT_URL set): destroy on the emulator, not in AWS.
[ -n "${AWS_ENDPOINT_URL:-}" ] && TF_VARS+=(-var "aws_endpoint=$AWS_ENDPOINT_URL" -var "db_ssl=${FLOCI_DB_SSL:-disable}")
"$TF" init -input=false >/dev/null
# Make sure no chaos setting survives (it would not block destroy, but keeps the state clean).
aws lambda delete-function-concurrency --function-name "$("$TF" output -json functions | "$PY" -c 'import json,sys;print(json.load(sys.stdin)["merchant-worker"])')" 2>/dev/null || true
echo "Destroying... Lambda VPC network interfaces can take 10-20 minutes to be released."
"$TF" destroy -input=false -auto-approve "${TF_VARS[@]}"
rm -f "$HERE/client/outputs.json"
echo "All prototype resources destroyed."
