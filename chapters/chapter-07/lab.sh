#!/usr/bin/env bash
set -euo pipefail

make_name() {
    local label=$1
    printf 'Preparing label\n' >&2
    printf '%s.txt\n' "$label"
}
name=$(make_name "daily report")
printf 'Captured: <%s>\n' "$name"
