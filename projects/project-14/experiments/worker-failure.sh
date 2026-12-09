#!/usr/bin/env bash

set -u
set -o pipefail

umask 077

APP_ROOT=$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 5

source "$APP_ROOT/lib/common.sh"
source "$APP_ROOT/lib/validation.sh"
source "$APP_ROOT/lib/request.sh"
source "$APP_ROOT/lib/assessment.sh"
source "$APP_ROOT/lib/worker.sh"
source "$APP_ROOT/lib/controller.sh"
source "$APP_ROOT/lib/report.sh"

monitor_endpoint() {
    return 5
}

prepare_report_root "$APP_ROOT/reports" ||
    exit 5

run_dir=$(
    mktemp -d "$APP_ROOT/reports/experiment.XXXXXXXX"
) || exit 5

jq '
    .endpoints = [.endpoints[0]]
' "$APP_ROOT/config/endpoints.json" \
    > "$run_dir/config.json" || exit 5

validate_configuration "$run_dir/config.json" ||
    exit 4

started_at=$(utc_timestamp)

run_monitoring \
    "$run_dir/config.json" \
    1 \
    "$run_dir" || exit 5

collect_endpoint_results \
    "$run_dir/config.json" \
    "$run_dir" || exit 5

generate_report \
    "$run_dir" \
    "$started_at" \
    "$(utc_timestamp)" \
    1 || exit 5

jq '{
    overall,
    complete,
    summary,
    endpoints
}' "$run_dir/report.json"

state_to_exit_status ERROR
exit "$?"
