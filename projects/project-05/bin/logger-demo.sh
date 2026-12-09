#!/usr/bin/env bash

# Project 05 — Logging interface demonstration

script_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 1

project_dir=$(dirname -- "$script_dir")

source "$project_dir/lib/logger.sh" || exit 1

level=${1:-INFO}
log_file=${2:-"$project_dir/logs/demo.log"}

if ! log_init logger-demo "$level" "$log_file"; then
    exit 1
fi

result=0

log_debug "Loading demonstration configuration" || result=1

log_info "Demonstration started" || result=1

log_warn "Optional dependency unavailable" || result=1

log_error "Simulated operation failed" || result=1

log_info "Demonstration completed" || result=1

log_close || result=1

exit "$result"
