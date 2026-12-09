#!/usr/bin/env bash
set -euo pipefail

printf '%s\n' 'inventory,200' 'orders,503' 'inventory,200' |
    awk -F, '$2 >= 500 { print $1, $2 }'
