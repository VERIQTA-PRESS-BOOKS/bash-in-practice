#!/usr/bin/env bash

usage=85
warning_threshold=75
critical_threshold=90

if [[ "$usage" -ge "$critical_threshold" ]]; then
    printf 'CRITICAL: Usage is %s%%\n' "$usage"

elif [[ "$usage" -ge "$warning_threshold" ]]; then
    printf 'WARNING: Usage is %s%%\n' "$usage"

else
    printf 'OK: Usage is %s%%\n' "$usage"
fi
