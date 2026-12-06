#!/usr/bin/env bash
# Direct checks of web (:8080) and api (:8000) on each backend.
# Run on lab01-client. Override targets with:
#   BACKENDS="app01=10.71.1.31 app02=10.71.1.32" tests/check-backends.sh
set -euo pipefail

BACKENDS=${BACKENDS:-"app01=10.71.1.31 app02=10.71.1.32"}
fails=0

get() { curl -s -m 3 "$@"; }
status_is() { [ "$(get -o /dev/null -w '%{http_code}' "$1" || true)" = "$2" ]; }
body_has() { get "$1" | grep -qF "$2"; }

check() {
  local desc=$1; shift
  if "$@"; then
    echo "PASS  $desc"
  else
    echo "FAIL  $desc"
    fails=$((fails + 1))
  fi
}

for entry in $BACKENDS; do
  name=${entry%%=*}
  addr=${entry#*=}
  # source IP this client uses to reach the backend (expected in whoami)
  me=$(ip -4 route get "$addr" | grep -o 'src [0-9.]*' | cut -d' ' -f2)

  check "$name web /health returns 200"      status_is "http://$addr:8080/health" 200
  check "$name api /health returns 200"      status_is "http://$addr:8000/health" 200
  check "$name web names itself"             body_has  "http://$addr:8080/" "service=web backend=$name"
  check "$name api names itself"             body_has  "http://$addr:8000/api/" "\"backend\":\"$name\""
  check "$name whoami reports client $me"    body_has  "http://$addr:8000/api/whoami" "\"client\":\"$me\""
  check "$name /api/fail returns 500"        status_is "http://$addr:8000/api/fail" 500
done

if [ "$fails" -eq 0 ]; then
  echo "All checks passed."
else
  echo "$fails check(s) failed."
  exit 1
fi
