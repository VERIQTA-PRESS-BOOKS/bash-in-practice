#!/usr/bin/env bash
set -euo pipefail

if grep -qx green <<< 'blue'; then
    printf 'Found a match\n'
else
    status=$?
    printf 'grep returned %s\n' "$status"
fi
