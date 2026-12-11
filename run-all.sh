#!/usr/bin/env bash
# Runs every comparison and saves the output under results/<date>/.
set -euo pipefail
cd "$(dirname "$0")"
out="results/$(date +%Y-%m-%d)"
mkdir -p "$out"
for d in comparisons/*/; do
  name="$(basename "$d")"
  echo ">> $name"
  "./${d}run.sh" 2>&1 | tee "$out/$name.txt"
done
{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "runs: ${RUNS:-10}"
  echo "host: $(uname -sm)"
} > "$out/run-info.txt"
echo "saved to $out"
