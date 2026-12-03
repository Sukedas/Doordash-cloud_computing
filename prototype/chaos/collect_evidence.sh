#!/usr/bin/env bash
# Captures what is deployed and the state of every component of the slice.
# Output: delivery_4/evidence/00_deployment.md
# MSYS_NO_PATHCONV=1 on the log calls: Git Bash would otherwise rewrite "/aws/lambda/..." into a Windows path.
source "$(dirname "$0")/lib.sh"
TIMELINE=/dev/null
API_ID="$(tf 'o.get("api_id") or o["api_url"].split("//")[1].split(".")[0]')"
WORKER_FN="$(tf 'o["functions"]["merchant-worker"]')"
TABLE="$(tf 'o["transmission_table"]')"

{
  echo "#### Evidence 0 — deployed resources (AWS CLI, region $AWS_REGION)"
  echo
  echo "_Captured $(date -u '+%Y-%m-%d %H:%M UTC') with \`chaos/collect_evidence.sh\`._"
  echo
  echo '```text'
  echo "## Caller identity"; aws sts get-caller-identity --query '[Account,Arn]' --output text
  echo; echo "## API Gateway routes"
  aws apigatewayv2 get-routes --api-id "$API_ID" --query 'Items[].RouteKey' --output text
  echo; echo "## Lambda functions (runtime, memory, timeout, VPC subnets)"
  aws lambda list-functions --query "Functions[?starts_with(FunctionName,'dd-proto')].[FunctionName,Runtime,MemorySize,Timeout,length(VpcConfig.SubnetIds || \`[]\`)]" --output text
  echo; echo "## SQS event source mappings"
  aws lambda list-event-source-mappings --query "EventSourceMappings[?contains(FunctionArn,'dd-proto')].[FunctionArn,EventSourceArn,BatchSize,State,FunctionResponseTypes[0]]" --output text
  echo; echo "## Queues (visible / in flight)"
  for q in merchant_orders merchant_orders_dlq order_inbox order_inbox_dlq order_events; do
    url="$(tf 'o["queues"].get("'"$q"'", "")')"
    [ -n "$url" ] && echo "$q $(queue_depth "$url")"
  done
  echo; echo "## RDS (status, AZ, secondary AZ, Multi-AZ)"; db_status
  aws rds describe-db-instances --db-instance-identifier "$(tf 'o["db_instance_id"]')" \
    --query 'DBInstances[0].[DBInstanceClass,Engine,EngineVersion,StorageEncrypted,PubliclyAccessible,BackupRetentionPeriod]' --output text
  echo; echo "## DynamoDB merchant transmissions (item count, sample)"
  aws dynamodb scan --table-name "$TABLE" --select COUNT --query Count --output text
  aws dynamodb scan --table-name "$TABLE" --max-items 3 --query 'Items[].[order_id.S,outcome.S,transmitted_at.S]' --output text
  echo; echo "## Order database statistics (admin function)"; admin '{"action":"stats"}'; echo
  echo; echo "## Worker log excerpt (last 10 transmissions)"
  MSYS_NO_PATHCONV=1 aws logs filter-log-events --log-group-name "/aws/lambda/$WORKER_FN" --filter-pattern '"merchant_transmission"' \
    --max-items 10 --query 'events[].message' --output text | tr '\t' '\n' | cut -c1-220
  echo; echo "## Detection signal in the logs: rejected checkouts (event database_unavailable, order-api)"
  MSYS_NO_PATHCONV=1 aws logs filter-log-events --log-group-name "/aws/lambda/$(tf 'o["functions"]["order-api"]')" \
    --filter-pattern '"database_unavailable"' --query 'length(events)' --output text
  echo; echo "## CloudWatch alarms"; alarm_states
  echo; echo "## Alarm transitions to ALARM (history)"
  aws cloudwatch describe-alarm-history --history-item-type StateUpdate --max-items 200 \
    --query "AlarmHistoryItems[?starts_with(AlarmName,'dd-proto') && contains(HistorySummary,'to ALARM')].[Timestamp,AlarmName,HistorySummary]" \
    --output text
  if emulated; then
    echo "(Floci emulates the AWS/SQS queue metrics, so queue alarms fire, but it publishes no AWS/Lambda,"
    echo " API Gateway, RDS or EMF custom metrics: alarms on those see missing data and stay OK.)"
  fi
  echo '```'
} > "$EVIDENCE/00_deployment.md"
echo "Evidence written to $EVIDENCE/00_deployment.md"

# Screenshots: save PNG files in delivery_4/evidence/screenshots/ — the PDF build adds every one of them.
mkdir -p "$EVIDENCE/screenshots"
