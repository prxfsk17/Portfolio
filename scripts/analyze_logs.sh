#!/usr/bin/env bash
# Summarizes Caddy access logs (JSON format) read from a file or from standard input.
#
# Usage: analyze_logs.sh [-n TOP] [-e MAX_5XX_PERCENT] [FILE]
#   -n  how many rows to show in each "top" list (default: 5)
#   -e  exit with code 1 if the share of 5xx responses is above this percent (default: 5)
#
# Example on the server:
#   docker compose -f docker-compose.prod.yml logs --no-log-prefix caddy | ./scripts/analyze_logs.sh
#
# Needs jq (sudo apt-get install -y jq). Lines that are not access-log JSON are ignored.
# Exit codes: 0 ok | 1 too many 5xx responses | 3 bad usage, missing jq or no access-log lines
set -euo pipefail

TOP=5
MAX_5XX=5

usage() {
  sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

while getopts "n:e:h" opt; do
  case "$opt" in
    n) TOP="$OPTARG" ;;
    e) MAX_5XX="$OPTARG" ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 3 ;;
  esac
done
shift $((OPTIND - 1))

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required (sudo apt-get install -y jq)" >&2
  exit 3
fi
if ! [[ "$TOP" =~ ^[0-9]+$ ]] || ! [[ "$MAX_5XX" =~ ^[0-9]+$ ]]; then
  echo "error: -n and -e must be non-negative integers" >&2
  exit 3
fi

entries=$(mktemp)
trap 'rm -f "$entries"' EXIT

# Keep only access-log entries and put them into one JSON array
jq -Rn '[inputs | fromjson? | select(type == "object" and ((.logger // "") | startswith("http.log.access")))]' \
  "${@:--}" > "$entries"

total=$(jq 'length' "$entries")
if [ "$total" -eq 0 ]; then
  echo "no access-log lines found (is the 'log' block enabled in the Caddyfile?)" >&2
  exit 3
fi

table() {
  if command -v column >/dev/null 2>&1; then column -t -s "$(printf "\t")"; else tr "\t" " "; fi
}

echo "== Requests: $total =="
echo
echo "== Responses by status class =="
jq -r 'group_by((.status / 100) | floor) | map("\(.[0].status / 100 | floor)xx\t\(length)") | .[]' "$entries" | table
echo
echo "== Top $TOP paths =="
jq -r --argjson n "$TOP" 'group_by(.request.uri | split("?")[0]) | map({p: (.[0].request.uri | split("?")[0]), c: length}) | sort_by(-.c) | .[:$n][] | "\(.c)\t\(.p)"' "$entries" | table
echo
echo "== Top $TOP client IPs =="
jq -r --argjson n "$TOP" 'group_by(.request.remote_ip // .request.client_ip) | map({p: (.[0].request.remote_ip // .[0].request.client_ip), c: length}) | sort_by(-.c) | .[:$n][] | "\(.c)\t\(.p)"' "$entries" | table
echo
echo "== Slowest $TOP requests (seconds) =="
jq -r --argjson n "$TOP" 'sort_by(-.duration) | .[:$n][] | "\(.duration * 1000 | round / 1000)\t\(.status)\t\(.request.method)\t\(.request.uri)"' "$entries" | table
echo
echo "== Paths with 5xx responses =="
errors=$(jq -r '[.[] | select(.status >= 500)] | group_by(.request.uri | split("?")[0]) | map("\(length)\t\(.[0].request.uri | split("?")[0])") | .[]' "$entries")
if [ -n "$errors" ]; then table <<<"$errors"; else echo "none"; fi
echo

server_errors=$(jq '[.[] | select(.status >= 500)] | length' "$entries")
percent=$(jq -n --argjson e "$server_errors" --argjson t "$total" '($e * 1000 / $t | round) / 10')
echo "5xx share: ${percent}% ($server_errors of $total), threshold ${MAX_5XX}%"
if jq -en --argjson p "$percent" --argjson m "$MAX_5XX" '$p > $m' >/dev/null; then
  echo "ALERT: too many server errors" >&2
  exit 1
fi
