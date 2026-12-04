#!/bin/bash
# Measures HeadPilot's average CPU and Energy Impact (same number as Activity Monitor).
# Usage: scripts/measure-energy.sh [seconds]     (default 60)
# Run it once for each situation you care about, e.g.:
#   AirPods in, HeadPilot on · AirPods in, head pointer on · HeadPilot paused · AirPods out
set -euo pipefail
SECS="${1:-60}"
PID="$(pgrep -nx HeadPilot || true)"   # newest, in case more than one copy is running
[[ -z "$PID" ]] && { echo "HeadPilot isn't running."; exit 1; }
SAMPLES=$(( SECS / 2 ))
echo "Sampling HeadPilot (pid $PID) for ${SECS}s…"
top -l $(( SAMPLES + 1 )) -s 2 -pid "$PID" -stats pid,cpu,power 2>/dev/null \
  | awk -v pid="$PID" '$1 == pid { n++; if (n > 1) { c += $2; p += $3; if ($2 > mc) mc = $2 } }
      END { if (n > 1) printf "Average CPU: %.2f%%   Peak CPU: %.1f%%   Average Energy Impact: %.2f\n", c/(n-1), mc, p/(n-1) }'
echo "Memory: $(( $(ps -o rss= -p "$PID") / 1024 )) MB"
