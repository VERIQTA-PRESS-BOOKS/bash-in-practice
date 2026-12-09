#!/usr/bin/env bash
set -eu

if [[ $(uname -s) != Linux ]] ||
    (( BASH_VERSINFO[0] < 5 || (BASH_VERSINFO[0] == 5 && BASH_VERSINFO[1] < 2) )); then
    printf 'Use a Linux lab with Bash 5.2 or later. See resources/setup.md.\n' >&2
    exit 1
fi

failed=0
for tool in git python3 jq curl tar gzip flock timeout shellcheck bats; do
    if command -v "$tool" > /dev/null; then
        printf 'Available: %s\n' "$tool"
    else
        printf 'Missing: %s\n' "$tool" >&2
        failed=1
    fi
done
exit "$failed"
