#!/usr/bin/env bash

# Project 05 — System health checker

script_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 2

project_dir=$(dirname -- "$script_dir")

source "$project_dir/lib/logger.sh" || exit 2

level=${LOG_LEVEL:-INFO}
log_file=${HEALTH_LOG:-"$project_dir/logs/health-check.log"}

config_file=${HEALTH_CONFIG:-"$project_dir/fixtures/application.conf"}

service_report=${HEALTH_REPORT:-"$project_dir/fixtures/service-report.txt"}

optional_config="$project_dir/fixtures/override.conf"

if ! log_init health-check "$level" "$log_file"; then
    exit 2
fi

checks_failed=0
logging_failed=0

log_info "Health assessment started" || logging_failed=1

# Check hostname availability.

if host=$(hostname); then
    log_info "Hostname available: $host" || logging_failed=1
else
    log_error "Hostname lookup failed" || logging_failed=1
    checks_failed=$((checks_failed + 1))
fi

# Check required configuration.

if [[ -f $config_file && -r $config_file ]]; then
    log_info "Required configuration is readable" || logging_failed=1
else
    log_error "Required configuration unavailable" || logging_failed=1
    checks_failed=$((checks_failed + 1))
fi

# Check simulated service report.

if [[ -f $service_report && -r $service_report ]]; then

    grep -Fxq -- 'STATUS=running' "$service_report"
    report_status=$?

    case $report_status in
        0)
            log_info "Simulated service status: running" ||
                logging_failed=1
            ;;
        1)
            log_error "Simulated service is not running" ||
                logging_failed=1

            checks_failed=$((checks_failed + 1))
            ;;
        *)
            log_error "Service report inspection failed" ||
                logging_failed=1

            checks_failed=$((checks_failed + 1))
            ;;
    esac

else

    log_error "Service report unavailable" || logging_failed=1
    checks_failed=$((checks_failed + 1))

fi

# Check optional configuration.

if [[ -f $optional_config && -r $optional_config ]]; then
    log_debug "Optional override is available" || logging_failed=1
else
    log_warn "Optional override is unavailable" || logging_failed=1
fi

# Report the assessment outcome.

log_info "Health assessment completed: failures=$checks_failed" ||
    logging_failed=1

log_close || logging_failed=1

# Logging failures have higher exit-status precedence.

if (( logging_failed != 0 )); then
    exit 2
elif (( checks_failed != 0 )); then
    exit 1
else
    exit 0
fi
