#!/usr/bin/env bash

collect_endpoint_results() {
    local config_file=$1
    local run_dir=$2

    local endpoint_id result_file
    local id_file

    id_file="$run_dir/endpoint-ids.txt"

    jq -r '.endpoints[].id' "$config_file" \
        > "$id_file" ||
        return "$EXIT_INTERNAL"

    : > "$run_dir/results.jsonl" ||
        return "$EXIT_INTERNAL"

    while IFS= read -r endpoint_id
    do
        result_file="$run_dir/endpoints/$endpoint_id/result.json"

        if ! validate_worker_result \
            "$result_file" "$endpoint_id"
        then
            error_message \
                "Invalid result for endpoint: $endpoint_id"

            return "$EXIT_INTERNAL"
        fi

        jq -c . "$result_file" \
            >> "$run_dir/results.jsonl" ||
            return "$EXIT_INTERNAL"

    done < "$id_file"

    return 0
}

generate_report() {
    local run_dir=$1
    local started_at=$2
    local finished_at=$3
    local jobs=$4

    local expected_total

    expected_total=$(
        jq -er '.endpoints | length' \
            "$run_dir/config.json"
    ) || return "$EXIT_INTERNAL"

    jq -s \
        --arg application "apimon" \
        --arg version "$APIMON_VERSION" \
        --arg started_at "$started_at" \
        --arg finished_at "$finished_at" \
        --argjson concurrency "$jobs" \
        --argjson expected_total "$expected_total" '

        . as $results

        | if length != $expected_total
          then error("Incomplete result collection")
          else .
          end

        | {
            schema_version: 1,
            application: $application,
            version: $version,
            started_at: $started_at,
            finished_at: $finished_at,
            concurrency: $concurrency,

            complete: (
                all($results[]; .complete == true)
            ),

            overall: (
                if any($results[]; .state == "ERROR")
                then "ERROR"

                elif any(
                    $results[];
                    .state == "UNHEALTHY"
                )
                then "UNHEALTHY"

                elif any(
                    $results[];
                    .state == "UNKNOWN"
                    or .complete == false
                )
                then "UNKNOWN"

                elif any(
                    $results[];
                    .state == "DEGRADED"
                )
                then "DEGRADED"

                else "HEALTHY"
                end
            ),

            summary: {
                total: ($results | length),

                healthy: (
                    [$results[] |
                        select(.state == "HEALTHY")]
                    | length
                ),

                degraded: (
                    [$results[] |
                        select(.state == "DEGRADED")]
                    | length
                ),

                unhealthy: (
                    [$results[] |
                        select(.state == "UNHEALTHY")]
                    | length
                ),

                unknown: (
                    [$results[] |
                        select(.state == "UNKNOWN")]
                    | length
                ),

                errors: (
                    [$results[] |
                        select(.state == "ERROR")]
                    | length
                ),

                incomplete: (
                    [$results[] |
                        select(.complete == false)]
                    | length
                ),

                attempts: (
                    [$results[].attempts]
                    | add // 0
                )
            },

            endpoints: $results
        }

    ' "$run_dir/results.jsonl" \
        > "$run_dir/report.tmp" ||
        return "$EXIT_INTERNAL"

    mv -- \
        "$run_dir/report.tmp" \
        "$run_dir/report.json" ||
        return "$EXIT_INTERNAL"

    return 0
}

validate_report() {
    local report_file=$1

    [[ -f "$report_file" &&
       -r "$report_file" ]] || return 1

    jq -e -s '

        length == 1
        and (
            .[0]
            | type == "object"
            and .schema_version == 1
            and .application == "apimon"
            and (.complete | type == "boolean")
            and (.summary | type == "object")
            and (.endpoints | type == "array")
            and (
                .summary.total
                == (.endpoints | length)
            )
            and (
                .overall as $state
                | [
                    "HEALTHY",
                    "DEGRADED",
                    "UNHEALTHY",
                    "UNKNOWN",
                    "ERROR"
                ]
                | index($state) != null
            )
        )

    ' "$report_file" >/dev/null 2>&1
}

render_text_report() {
    local report_file=$1

    validate_report "$report_file" ||
        return "$EXIT_USAGE"

    jq -r '

        "APIMON OPERATIONAL REPORT",
        "========================================",
        "Started:      \(.started_at)",
        "Finished:     \(.finished_at)",
        "Concurrency:  \(.concurrency)",
        "Overall:      \(.overall)",
        "Complete:     \(.complete)",
        "",
        "ENDPOINT ASSESSMENTS",
        "----------------------------------------",

        (
            .endpoints[]

            | "\(.id): \(.state)",
              "  HTTP:     \(.http_status // "N/A")",
              "  Latency:  \(
                  if .latency_ms == null
                  then "N/A"
                  else "\(.latency_ms) ms"
                  end
              )",
              "  Attempts: \(.attempts)",
              "  Reason:   \(.reason)",
              ""
        ),

        "SUMMARY",
        "----------------------------------------",
        "Total:       \(.summary.total)",
        "Healthy:     \(.summary.healthy)",
        "Degraded:    \(.summary.degraded)",
        "Unhealthy:   \(.summary.unhealthy)",
        "Unknown:     \(.summary.unknown)",
        "Errors:      \(.summary.errors)",
        "Incomplete:  \(.summary.incomplete)",
        "Attempts:    \(.summary.attempts)"

    ' "$report_file"
}

publish_latest_report() {
    local report_root=$1
    local run_dir=$2

    local run_name temporary_link

    run_name=${run_dir##*/}

    temporary_link="$report_root/.latest.$run_name"

    ln -s -- \
        "$run_name/report.json" \
        "$temporary_link" ||
        return "$EXIT_INTERNAL"

    if ! mv -Tf -- \
        "$temporary_link" \
        "$report_root/latest.json"
    then
        rm -f -- "$temporary_link"

        return "$EXIT_INTERNAL"
    fi

    return 0
}
