#!/usr/bin/env bash

# Disk Usage Monitoring and Alerting Tool
# Bash in Practice — Project 03

set -o pipefail

# Monitoring configuration

target=${MONITOR_TARGET:-/}
warning=${WARNING_THRESHOLD:-75}
critical=${CRITICAL_THRESHOLD:-90}
log_file=${MONITOR_LOG:-logs/disk-monitor.log}
fixture=${MONITOR_FIXTURE:-}

# Validate threshold format

if [[ ! $warning =~ ^(0|[1-9][0-9]{0,2})$ ||
      ! $critical =~ ^(0|[1-9][0-9]{0,2})$ ]]; then

    printf 'UNKNOWN: Invalid threshold format\n' >&2
    exit 3
fi

# Validate threshold policy

if (( warning < 1 ||
      critical > 100 ||
      warning >= critical )); then

    printf 'UNKNOWN: Invalid threshold policy\n' >&2
    exit 3
fi

# Validate monitoring target

if [[ ! -d "$target" ]]; then
    printf 'UNKNOWN: Invalid target directory\n' >&2
    exit 3
fi

# Collect filesystem information

if [[ -n "$fixture" ]]; then

    if ! raw=$(cat -- "$fixture"); then
        printf 'UNKNOWN: Cannot read fixture\n' >&2
        exit 3
    fi

    mode=fixture

else

    if ! raw=$(LC_ALL=C df --output=pcent -- "$target"); then
        printf 'UNKNOWN: Filesystem collection failed\n' >&2
        exit 3
    fi

    mode=live

fi

# Extract utilization percentage

if ! usage_text=$(printf '%s\n' "$raw" |
    tail -n 1 |
    tr -d '[:blank:]'); then

    printf 'UNKNOWN: Parsing failed\n' >&2
    exit 3
fi

# Validate collected utilization

if [[ ! $usage_text =~ ^(0|[1-9][0-9]{0,8})%$ ]]; then
    printf 'UNKNOWN: Invalid utilization data\n' >&2
    exit 3
fi

usage=${usage_text%\%}

# Evaluate monitoring thresholds

if (( usage >= critical )); then

    state=CRITICAL
    status=2

elif (( usage >= warning )); then

    state=WARNING
    status=1

else

    state=OK
    status=0

fi

# Generate timestamp

if ! timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ'); then
    printf 'UNKNOWN: Timestamp failed\n' >&2
    exit 3
fi

# Construct monitoring report

printf -v report \
    '%s mode=%s state=%s usage=%s%% warning=%s%% critical=%s%% target=%q' \
    "$timestamp" \
    "$mode" \
    "$state" \
    "$usage" \
    "$warning" \
    "$critical" \
    "$target"

# Record monitoring event

if ! printf '%s\n' "$report" >> "$log_file"; then
    printf 'UNKNOWN: Cannot write monitoring log\n' >&2
    exit 3
fi

# Display monitoring report

printf '%s\n' "$report"

# Return monitoring result

exit "$status"
