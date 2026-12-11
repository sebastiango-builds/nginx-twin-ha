#!/usr/bin/env bash
# Timestamped request loop for failover tests. It only records;
# the failure (stop nginx, power off the VM) is triggered by hand.
# Usage: tests/failover-loop.sh [url] [requests] [interval-seconds]
#   defaults: http://10.71.1.20/api/  120  0.5
# Keep a copy of the output:  tests/failover-loop.sh | tee loop.log
set -euo pipefail

URL=${1:-http://10.71.1.20/api/}
COUNT=${2:-120}
INTERVAL=${3:-0.5}
TIMEOUT=${TIMEOUT:-1}

total=0; failed=0
last_ok=""; last_ok_before=""; first_fail=""; recovered=""

for _ in $(seq 1 "$COUNT"); do
  now=$(date +%s.%N)
  ts=$(date +%T.%3N)
  code=$(curl -s -m "$TIMEOUT" -o /dev/null -w '%{http_code}' "$URL" || true)
  echo "$ts $code"
  total=$((total + 1))

  if [ "$code" = 200 ]; then
    if [ -n "$first_fail" ] && [ -z "$recovered" ]; then
      recovered="$now|$ts"
    fi
    last_ok="$now|$ts"
  else
    failed=$((failed + 1))
    if [ -z "$first_fail" ]; then
      first_fail=$ts
      last_ok_before=$last_ok
    fi
  fi
  sleep "$INTERVAL"
done

echo "# url: $URL  requests: $total  failed: $failed"
if [ -z "$first_fail" ]; then
  echo "# no failed requests"
elif [ -z "$recovered" ]; then
  echo "# first failure at $first_fail, no recovery during the run"
else
  a=${last_ok_before%%|*}; b=${recovered%%|*}
  echo "# last OK before outage: ${last_ok_before##*|}"
  echo "# first OK after outage: ${recovered##*|}"
  awk -v a="${a:-0}" -v b="$b" 'BEGIN { printf "# interruption (upper bound): %.1f s\n", b - a }'
fi
