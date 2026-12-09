#!/usr/bin/env bash
set -euo pipefail

scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
printf 'sample\n' > "$scratch/daily report.txt"
find "$scratch" -type f -print
stat --format='%n %s bytes' -- "$scratch/daily report.txt"
