#!/usr/bin/env bash
set -euo pipefail

set +e
false | true
statuses=("${PIPESTATUS[@]}")
set -e
printf 'Stage status: %s\n' "${statuses[@]}"
