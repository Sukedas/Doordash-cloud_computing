#!/usr/bin/env bash
# Provisions the Delivery 4 vertical slice in an AWS Academy Learner Lab account.
#   ./setup.sh            build the Lambda packages, terraform apply, smoke test
#   ./setup.sh --plan     build + terraform plan only
# Requirements: AWS CLI v2 with Learner Lab credentials, Terraform >= 1.5, Python 3.10+ with pip.
# Floci mode: with AWS_ENDPOINT_URL set (e.g. http://localhost:4566) the same Terraform is applied to the
# Floci emulator instead of AWS (see floci/README.md; floci/run_floci.sh sets everything up).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD="$HERE/build"
INFRA="$HERE/infrastructure"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"
case "$REGION" in us-east-1|us-west-2) ;; *)
  echo "Region $REGION is not available in AWS Academy Learner Lab; using us-east-1"; REGION=us-east-1;;
esac
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"
# AWS CloudShell keeps only 1 GB in $HOME; the AWS provider is several hundred MB, so keep
# Terraform's working data in /tmp there (teardown.sh re-initialises it if the session restarted).
if [ "${AWS_EXECUTION_ENV:-}" = "CloudShell" ] || [ "$(id -un 2>/dev/null)" = "cloudshell-user" ]; then
  export TF_DATA_DIR="${TF_DATA_DIR:-/tmp/dd-proto-terraform}"
fi

say()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

PY="$(command -v python3 || command -v python || true)"
[ -n "$PY" ] || fail "Python 3 is required"

FLOCI=0; [ -n "${AWS_ENDPOINT_URL:-}" ] && FLOCI=1
if [ "$FLOCI" -eq 1 ]; then
  export AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID:-test}" AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY:-test}"
  echo "Floci mode: deploying to the emulator at $AWS_ENDPOINT_URL (no AWS account is used)"
fi
# Terraform or OpenTofu (same language; OpenTofu is used where the HashiCorp registry is unreachable).
TF="$(command -v terraform || command -v tofu || true)"

say "Checking tools"
command -v aws >/dev/null || fail "AWS CLI v2 is required (https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)"
if [ -z "$TF" ]; then
  if [ "$(uname -s)" = "Linux" ]; then
    say "Terraform not found: installing 1.9.8 into ~/bin (Learner Lab terminal / CloudShell)"
    mkdir -p "$HOME/bin"
    curl -fsSL -o /tmp/terraform.zip https://releases.hashicorp.com/terraform/1.9.8/terraform_1.9.8_linux_amd64.zip
    (cd /tmp && unzip -oq terraform.zip && mv terraform "$HOME/bin/")
    export PATH="$HOME/bin:$PATH"; TF="$HOME/bin/terraform"
  else
    fail "Terraform >= 1.5 is required (https://developer.hashicorp.com/terraform/install)"
  fi
fi
"$TF" version | head -1
"$PY" --version

say "Checking AWS credentials (copy them from Learner Lab > AWS Details > AWS CLI)"
aws sts get-caller-identity --output table || fail "No valid AWS credentials. Start the lab and paste them into ~/.aws/credentials"
if [ "$FLOCI" -eq 1 ] && ! aws iam get-role --role-name LabRole >/dev/null 2>&1; then
  # AWS Academy pre-creates LabRole; on the emulator the slice creates an equivalent role itself.
  aws iam create-role --role-name LabRole --query Role.Arn --output text --assume-role-policy-document \
    '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
fi
if ! aws iam get-role --role-name LabRole --query Role.Arn --output text >/dev/null 2>&1; then
  echo "WARNING: could not read IAM role LabRole (read access may be restricted in this lab)."
  echo "         Terraform will fail at 'data.aws_iam_role.lab' if the role really does not exist."
fi

say "Building Lambda packages in $BUILD"
rm -rf "$BUILD"
mkdir -p "$BUILD/order_service" "$BUILD/merchant_worker"
cp "$HERE"/src/order_service/*.py "$HERE/src/order_service/schema.sql" "$BUILD/order_service/"
cp "$HERE"/src/merchant_worker/*.py "$BUILD/merchant_worker/"
"$PY" -m pip install --quiet --upgrade --target "$BUILD/order_service" \
  --platform manylinux2014_x86_64 --implementation cp --python-version 3.12 --only-binary=:all: \
  -r "$HERE/src/order_service/requirements.txt"
if [ "$FLOCI" -eq 1 ]; then
  echo "Floci mode: no RDS CA bundle (the emulated PostgreSQL uses its own certificate or no TLS)"
elif curl -fsSL -o "$BUILD/order_service/rds-global-bundle.pem" \
     https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem; then
  echo "RDS CA bundle downloaded: TLS to PostgreSQL is fully verified"
else
  rm -f "$BUILD/order_service/rds-global-bundle.pem"
  echo "RDS CA bundle not downloaded: TLS stays encrypted without certificate pinning"
fi

say "Terraform init/apply in $INFRA (RDS creation takes ~5-10 minutes)"
cd "$INFRA"
TF_VARS=(-var "region=$REGION" -var "build_dir=$BUILD")
# Floci: point the provider at the emulator. The stock postgres:16-alpine image has TLS off, so DB_SSL is
# disabled unless FLOCI_DB_SSL=require (the evidence run used a TLS-enabled image, see floci/README.md).
[ "$FLOCI" -eq 1 ] && TF_VARS+=(-var "aws_endpoint=$AWS_ENDPOINT_URL" -var "db_ssl=${FLOCI_DB_SSL:-disable}")
"$TF" init -input=false -upgrade >/dev/null
if [ "${1:-}" = "--plan" ]; then
  "$TF" plan -input=false "${TF_VARS[@]}"
  exit 0
fi
"$TF" apply -input=false -auto-approve "${TF_VARS[@]}"
"$TF" output -json > "$HERE/client/outputs.json"

API_URL="$("$TF" output -raw api_url)"
if [ "$FLOCI" -eq 1 ]; then
  # Floci serves an HTTP API under /restapis/<api-id>/<stage>/_user_request_ on the emulator port.
  API_URL="$AWS_ENDPOINT_URL/restapis/$("$TF" output -raw api_id)/\$default/_user_request_"
  "$PY" - "$HERE/client/outputs.json" "$API_URL" <<'PYEOF'
import json, sys
path, url = sys.argv[1], sys.argv[2]
o = json.load(open(path)); o["api_url"]["value"] = url
json.dump(o, open(path, "w"), indent=2)
PYEOF
fi
say "Smoke test: $API_URL/health?deep=true"
for i in 1 2 3 4 5 6; do
  if curl -fsS "$API_URL/health?deep=true"; then echo; break; fi
  echo "  not ready yet (attempt $i), waiting 10 s"; sleep 10
done

say "Done. Next steps"
cat <<EOF
  API base URL : $API_URL
  Dashboard    : $("$TF" output -raw dashboard_url)

  $PY client/demo_flow.py                 # end-to-end request flow (evidence 01)
  $PY client/load_test.py                 # latency distribution (evidence 02)
  ./chaos/collect_evidence.sh             # deployed resources and state (evidence 00)
  ./chaos/scenario_a.sh | scenario_b.sh | scenario_c.sh   # resilience drills (evidence 03-05)
  ./teardown.sh                           # destroy everything when finished
EOF
