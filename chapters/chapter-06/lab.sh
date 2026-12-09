#!/usr/bin/env bash
set -euo pipefail

while IFS= read -r line; do
    printf '<%s>\n' "$line"
done < <(printf '%s\n' 'first record' 'second record')
