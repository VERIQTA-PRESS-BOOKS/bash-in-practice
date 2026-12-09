#!/usr/bin/env bash
set -euo pipefail

printf 'Script: %s\n' "${0##*/}"
printf 'First argument: <%s>\n' "${1:-student}"
