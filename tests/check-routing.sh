#!/usr/bin/env bash
# Routing checks through a gateway or the VIP.
# Usage: tests/check-routing.sh [target-ip]     (default: VIP 10.71.1.20)
# Run on lab01-client with both backends up, because it expects both to answer.
set -euo pipefail

T=${1:-10.71.1.20}
BASE=http://$T
fails=0

# source IP this client uses to reach the target (expected in the forwarded headers)
me=$(ip -4 route get "$T" | grep -o 'src [0-9.]*' | cut -d' ' -f2)

get() { curl -s -m 3 "$@" || true; }
status_is() { [ "$(get -o /dev/null -w '%{http_code}' "$1")" = "$2" ]; }
contains() { [[ $1 == *"$2"* ]]; }
lacks() { [[ $1 != *"$2"* ]]; }

# number of different backends (app01, app02, ...) seen in 6 requests
distinct() {
  for _ in 1 2 3 4 5 6; do get "$1"; echo; done \
    | grep -o 'app[0-9][0-9]' | sort -u | wc -l || true
}

check() {
  local desc=$1; shift
  if "$@"; then
    echo "PASS  $desc"
  else
    echo "FAIL  $desc"
    fails=$((fails + 1))
  fi
}

web=$(get "$BASE/")
api=$(get "$BASE/api/")
# fake client-supplied headers: the gateway must replace them
who=$(get -H "X-Forwarded-For: 1.2.3.4" -H "X-Real-IP: 1.2.3.4" "$BASE/api/whoami")

echo "Target: $T (client address $me)"
check "/ is answered by the website pool"        contains "$web" "service=web"
check "/api/ is answered by the API pool"        contains "$api" '"service":"api"'
check "web pool uses both backends"              [ "$(distinct "$BASE/")" -eq 2 ]
check "api pool uses both backends"              [ "$(distinct "$BASE/api/")" -eq 2 ]
check "/api/whoami returns 200 (prefix kept)"    status_is "$BASE/api/whoami" 200
check "x-real-ip is the client $me"              contains "$who" "\"x-real-ip\":\"$me\""
check "x-forwarded-for is the client $me"        contains "$who" "\"x-forwarded-for\":\"$me\""
check "fake client header 1.2.3.4 is replaced"   lacks "$who" "1.2.3.4"
check "x-forwarded-proto is http"                contains "$who" '"x-forwarded-proto":"http"'
check "/gateway-health answers locally"          contains "$(get "$BASE/gateway-health")" "gateway ok"
check "/api/fail returns 500 (not retried)"      status_is "$BASE/api/fail" 500

if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
else
  echo "$fails check(s) failed."
  exit 1
fi
