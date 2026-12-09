#!/usr/bin/env bash
set -euo pipefail

file='daily report.txt'
printf 'One argument: <%s>\n' "$file"
unset region
printf 'Default: %s\n' "${region:-local}"
