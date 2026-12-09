#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' 'Filesystem utilization'
df -P -- /
printf '\n%s\n' 'Memory'
awk '/^Mem(Total|Available):/' /proc/meminfo
