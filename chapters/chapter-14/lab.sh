#!/usr/bin/env bash
set -euo pipefail

profile=lab
printf 'Parent: %s\n' "$profile"
bash -c 'printf "Child: %s\n" "${profile:-unset}"'
profile=temporary bash -c 'printf "Child override: %s\n" "$profile"'
