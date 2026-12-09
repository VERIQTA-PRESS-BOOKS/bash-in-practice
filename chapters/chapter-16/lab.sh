#!/usr/bin/env bash
set -euo pipefail

classify() {
    local usage=$1
    if (( usage >= 80 )); then printf 'warning'; else printf 'normal'; fi
}
[[ $(classify 79) == normal ]]
[[ $(classify 80) == warning ]]
printf 'Boundary checks passed\n'
