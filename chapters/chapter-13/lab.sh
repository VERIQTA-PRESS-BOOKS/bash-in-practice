#!/usr/bin/env bash
set -euo pipefail

(exit 7) &
child=$!
if wait "$child"; then
    printf 'Child succeeded\n'
else
    status=$?
    printf 'Child exited with status %s\n' "$status"
fi
