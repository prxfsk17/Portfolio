#!/usr/bin/env bash
# Checks that a URL answers with the expected HTTP status code.
#
# Usage: healthcheck.sh -u URL [-s STATUS] [-t TIMEOUT] [-r RETRIES] [-d DELAY]
#   -u  URL to check (required)
#   -s  expected HTTP status (default: 200)
#   -t  timeout of one request in seconds (default: 5)
#   -r  number of attempts (default: 1)
#   -d  pause between attempts in seconds (default: 3)
#
# Exit codes: 0 healthy | 1 unhealthy (wrong status) | 2 unreachable (timeout, DNS, connection) | 3 bad usage
set -euo pipefail

URL=""
EXPECTED=200
TIMEOUT=5
RETRIES=1
DELAY=3

usage() {
  sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while getopts "u:s:t:r:d:h" opt; do
  case "$opt" in
    u) URL="$OPTARG" ;;
    s) EXPECTED="$OPTARG" ;;
    t) TIMEOUT="$OPTARG" ;;
    r) RETRIES="$OPTARG" ;;
    d) DELAY="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 3 ;;
  esac
done

if [ -z "$URL" ]; then
  echo "error: -u URL is required" >&2
  usage >&2
  exit 3
fi
for value in "$EXPECTED" "$TIMEOUT" "$RETRIES" "$DELAY"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "error: -s, -t, -r and -d must be non-negative integers" >&2
    exit 3
  fi
done
if [ "$RETRIES" -lt 1 ]; then
  echo "error: -r must be at least 1" >&2
  exit 3
fi

result=2
for attempt in $(seq 1 "$RETRIES"); do
  # curl prints the HTTP status; it exits with an error if the server cannot be reached
  if code=$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" "$URL"); then
    if [ "$code" = "$EXPECTED" ]; then
      echo "OK: $URL returned HTTP $code (attempt $attempt/$RETRIES)"
      exit 0
    fi
    echo "attempt $attempt/$RETRIES: $URL returned HTTP $code, expected $EXPECTED" >&2
    result=1
  else
    echo "attempt $attempt/$RETRIES: $URL is unreachable" >&2
    result=2
  fi
  if [ "$attempt" -lt "$RETRIES" ]; then
    sleep "$DELAY"
  fi
done

echo "UNHEALTHY: $URL" >&2
exit "$result"
