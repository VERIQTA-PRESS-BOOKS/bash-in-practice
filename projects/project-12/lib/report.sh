#!/usr/bin/env bash

build_report() {
    local hostname=$1
    local kernel=$2
    local started=$3
    local finished=$4

    jq -s \
        --arg hostname "$hostname" \
        --arg kernel "$kernel" \
        --arg mode "$MODE" \
        --arg started "$started" \
        --arg finished "$finished" '

        . as $results |

        {
            total: length,
            ok: (
                map(select(.state == "OK")) |
                length
            ),
            warning: (
                map(select(.state == "WARNING")) |
                length
            ),
            critical: (
                map(select(.state == "CRITICAL")) |
                length
            ),
            unknown: (
                map(select(.state == "UNKNOWN")) |
                length
            ),
            skipped: (
                map(select(.state == "SKIPPED")) |
                length
            )
        } as $summary |

        (
            $summary.ok +
            $summary.warning +
            $summary.critical
        ) as $evaluated |

        {
            schema_version: 1,
            mode: $mode,
            hostname: $hostname,
            kernel: $kernel,
            started_at: $started,
            finished_at: $finished,

            complete: (
                $summary.unknown == 0 and
                $evaluated > 0
            ),

            overall: (
                if $summary.critical > 0 then
                    "CRITICAL"
                elif $summary.unknown > 0 or
                     $evaluated == 0 then
                    "UNKNOWN"
                elif $summary.warning > 0 then
                    "WARNING"
                else
                    "OK"
                end
            ),

            summary: $summary,
            results: $results
        }
    ' "$RESULTS_FILE"
}

render_text() {
    local report=$1

    jq -r '
        "LINUX SERVER HEALTH ASSESSMENT",
        "",
        "Host:        \(.hostname)",
        "Kernel:      \(.kernel)",
        "Mode:        \(.mode)",
        "Started:     \(.started_at)",
        "Completed:   \(.finished_at)",
        "Overall:     \(.overall)",
        "Complete:    \(.complete)",
        "",
        (
            .results[] |
            [
                .state,
                .id,
                .target,
                (
                    if .value == null then
                        "-"
                    else
                        "\(.value) \(.unit)"
                    end
                ),
                .message
            ] |
            @tsv
        ),
        "",
        "Total:       \(.summary.total)",
        "OK:          \(.summary.ok)",
        "Warning:     \(.summary.warning)",
        "Critical:    \(.summary.critical)",
        "Unknown:     \(.summary.unknown)",
        "Skipped:     \(.summary.skipped)"
    ' "$report"
}
