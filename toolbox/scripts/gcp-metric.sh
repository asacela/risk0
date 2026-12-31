#!/usr/bin/env bash
# Read-only Cloud Monitoring query for agents (used by /health). GET requests only; prints one line per series:
#   <label value> <point value>
# Usage: gcp-metric.sh <project> <hours> '<metric filter>' <aligner> [<reducer> <groupByField>] [--label <jq path>]
#   gcp-metric.sh my-proj 6 'metric.type="cloudsql.googleapis.com/database/cpu/utilization"' ALIGN_MAX
#   gcp-metric.sh my-proj 6 'metric.type="run.googleapis.com/request_count" AND metric.labels.response_code_class="5xx"' \
#     ALIGN_SUM REDUCE_SUM resource.labels.service_name
#   gcp-metric.sh <project> list alertPolicies|uptimeCheckConfigs   # config listing, one displayName per line
# One aggregation bucket covers the whole window, so each series gets one point (max/sum/p95 over the window).
set -euo pipefail
[ $# -ge 3 ] || { sed -n '2,9p' "$0"; exit 2; }
project=$1; hours=$2
token=$(gcloud auth print-access-token 2>/dev/null || gcloud auth application-default print-access-token)  # ADC still works when gcloud user login needs reauth
base="https://monitoring.googleapis.com/v3/projects/$project"

if [ "$hours" = list ]; then
  curl -sfG -H "Authorization: Bearer $token" "$base/$3" | jq -r --arg k "$3" '.[$k] // [] | .[] | .displayName'
  exit
fi

filter=$3; aligner=$4; reducer=${5:-}; group=${6:-}
secs=$((hours * 3600))
args=(--data-urlencode "filter=$filter"
      --data-urlencode "interval.startTime=$(date -u -v-"${hours}"H +%Y-%m-%dT%H:%M:%SZ)"
      --data-urlencode "interval.endTime=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      --data-urlencode "aggregation.alignmentPeriod=${secs}s"
      --data-urlencode "aggregation.perSeriesAligner=$aligner")
[ -n "$reducer" ] && args+=(--data-urlencode "aggregation.crossSeriesReducer=$reducer")
[ -n "$group" ] && args+=(--data-urlencode "aggregation.groupByFields=$group")

curl -sfG -H "Authorization: Bearer $token" "$base/timeSeries" "${args[@]}" | jq -r --arg g "${group:-}" '
  .timeSeries // [] | .[] |
  ( if $g == "" then (.resource.labels | .service_name // .database_id // .subscription_id // .instance_id // .instance_name // ([.[]] | last))
    else ($g | split(".")) as $p | (if $p[0] == "resource" then .resource.labels[$p[2]] else .metric.labels[$p[2]] end) end ) as $label |
  .points[0].value as $v |
  "\($label) \($v.doubleValue // $v.int64Value // $v.distributionValue.mean // "null")"'
