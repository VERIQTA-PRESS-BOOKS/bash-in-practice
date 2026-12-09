#!/usr/bin/env bash
set -euo pipefail

file='report-2026.txt'
year_pattern='^report-([0-9]{4})\.txt$'
[[ $file == *.txt ]] && printf 'Text filename\n'
if [[ $file =~ $year_pattern ]]; then
    printf 'Year: %s\n' "${BASH_REMATCH[1]}"
fi
