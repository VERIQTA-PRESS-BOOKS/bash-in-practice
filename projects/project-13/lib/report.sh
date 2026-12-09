#!/usr/bin/env bash

build_report() {
    local started=$1
    local finished=$2

    shift 2

    jq -s \
        --arg started "$started" \
        --arg finished "$finished" \
        --arg mode "$MODE" \
        --slurpfile policy "$POLICY" '

        . as $servers |

        {
            total: length,

            collected: (
                map(
                    select(
                        .collection.state == "COLLECTED"
                    )
                ) | length
            ),

            collection_failed: (
                map(
                    select(
                        .collection.state != "COLLECTED"
                    )
                ) | length
            ),

            compliant: (
                map(select(.audit.state == "PASS")) |
                length
            ),

            noncompliant: (
                map(select(.audit.state == "FAIL")) |
                length
            ),

            unknown: (
                map(select(.audit.state == "UNKNOWN")) |
                length
            ),

            not_evaluated: (
                map(
                    select(
                        .audit.state == "NOT_EVALUATED"
                    )
                ) | length
            ),

            incomplete: (
                map(select(.audit.complete != true)) |
                length
            ),

            internal_errors: (
                map(
                    select(
                        .collection.state == "INTERNAL_ERROR"
                    )
                ) | length
            )
        } as $summary |

        {
            schema_version: 1,
            mode: $mode,
            started_at: $started,
            finished_at: $finished,

            complete: (
                $summary.incomplete == 0 and
                $summary.collection_failed == 0
            ),

            overall: (
                if $summary.internal_errors > 0 then
                    "ERROR"
                elif $summary.noncompliant > 0 then
                    "NONCOMPLIANT"
                elif $summary.incomplete > 0 then
                    "INCOMPLETE"
                else
                    "COMPLIANT"
                end
            ),

            policy: $policy[0],
            summary: $summary,
            servers: $servers
        }

    ' "$@"
}

render_report() {
    local file=$1

    jq -r '
        "REMOTE INFRASTRUCTURE AUDIT",
        "",
        "Mode:       \(.mode)",
        "Overall:    \(.overall)",
        "Complete:   \(.complete)",
        "Started:    \(.started_at)",
        "Finished:   \(.finished_at)",
        "",
        (
            ["SERVER", "ROLE", "COLLECTION", "AUDIT"] |
            @tsv
        ),
        (
            .servers[] |
            [
                .server.id,
                .server.role,
                .collection.state,
                .audit.state
            ] |
            @tsv
        ),
        "",
        "Total servers:       \(.summary.total)",
        "Collected:           \(.summary.collected)",
        "Collection failures: \(.summary.collection_failed)",
        "Compliant:           \(.summary.compliant)",
        "Noncompliant:        \(.summary.noncompliant)",
        "Unknown:             \(.summary.unknown)",
        "Not evaluated:       \(.summary.not_evaluated)",
        "Incomplete:          \(.summary.incomplete)"
    ' "$file"
}
