#!/usr/bin/env bash
set -euo pipefail

items=('alpha' 'two words' '*')
declare -A ports=([web]=8080 [metrics]=9090)
printf '<%s>\n' "${items[@]}"
printf 'Metrics port: %s\n' "${ports[metrics]}"
