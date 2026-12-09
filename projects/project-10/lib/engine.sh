#!/usr/bin/env bash

validate_exception_records() {
    local policy=$1
    local exceptions=$2
    local record
    local expiration
    local normalized

    if ! jq -e \
        --slurpfile policy "$policy" \
        '
        all(
            .exceptions[];
            .rule_id as $id |
            any($policy[0].rules[]; .id == $id)
        )
        ' "$exceptions" >/dev/null
    then
        diagnostic ERROR "Exception references unknown rule"
        return "$EXIT_USAGE"
    fi

    jq -c '.exceptions[]' "$exceptions" \
        > "$WORK/exception-records.jsonl" ||
        return "$EXIT_INTERNAL"

    while IFS= read -r record
    do
        expiration=$(jq -r '.expires_at' <<< "$record") ||
            return "$EXIT_INTERNAL"

        normalized=$(
            date -u -d "$expiration" \
                '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null
        ) || return "$EXIT_USAGE"

        [[ $normalized == "$expiration" ]] ||
            return "$EXIT_USAGE"

    done < "$WORK/exception-records.jsonl"
}

apply_exception() {
    local id=$1
    local exceptions=$2
    local record
    local expiration
    local expiration_epoch

    RESULT_EXCEPTION=null

    [[ $RESULT_STATE == FAIL ]] ||
        return 0

    record=$(
        jq -c \
            --arg id "$id" \
            '
            [.exceptions[] | select(.rule_id == $id)]
            | .[0] // null
            ' "$exceptions"
    ) || return 1

    [[ $record != null ]] ||
        return 0

    expiration=$(jq -r '.expires_at' <<< "$record") ||
        return 1

    expiration_epoch=$(
        date -u -d "$expiration" '+%s'
    ) || return 1

    if (( expiration_epoch > SCAN_EPOCH )); then
        RESULT_STATE=EXEMPT
        RESULT_EXCEPTION=$record
    fi
}

scan_policy() {
    local policy=$1
    local exceptions=$2
    local rule
    local id
    local status

    SCAN_EPOCH=$(date -u '+%s') ||
        return "$EXIT_INTERNAL"

    SCAN_TIME=$(
        date -u -d "@$SCAN_EPOCH" \
            '+%Y-%m-%dT%H:%M:%SZ'
    ) || return "$EXIT_INTERNAL"

    jq -c '.rules[]' "$policy" \
        > "$WORK/rules.jsonl" ||
        return "$EXIT_INTERNAL"

    : > "$WORK/results.jsonl" ||
        return "$EXIT_INTERNAL"

    while IFS= read -r rule
    do
        id=$(jq -r '.id' <<< "$rule") ||
            return "$EXIT_INTERNAL"

        evaluate_rule "$rule" ||
            return "$EXIT_INTERNAL"

        apply_exception "$id" "$exceptions" ||
            return "$EXIT_INTERNAL"

        jq -cn \
            --argjson rule "$rule" \
            --arg state "$RESULT_STATE" \
            --arg reason "$RESULT_REASON" \
            --argjson observed "$RESULT_OBSERVED" \
            --argjson exception "$RESULT_EXCEPTION" \
            '
            {
                id: $rule.id,
                type: $rule.type,
                path: $rule.path,
                severity: $rule.severity,
                state: $state,
                reason: $reason,
                observed: $observed,
                exception: $exception
            }
            ' >> "$WORK/results.jsonl" ||
            return "$EXIT_INTERNAL"

    done < "$WORK/rules.jsonl"

    jq -s \
        --arg timestamp "$SCAN_TIME" \
        --slurpfile policy "$policy" \
        '
        {
            schema_version: 1,
            report_type: "compliance",
            policy_id: $policy[0].policy_id,
            evaluated_at: $timestamp,
            summary: {
                total: length,
                passed: (
                    map(select(.state == "PASS")) | length
                ),
                failed: (
                    map(select(.state == "FAIL")) | length
                ),
                exempted: (
                    map(select(.state == "EXEMPT")) | length
                ),
                errors: (
                    map(select(.state == "ERROR")) | length
                )
            },
            results: .
        }
        ' "$WORK/results.jsonl" \
        > "$WORK/report.json" ||
        return "$EXIT_INTERNAL"

    cat "$WORK/report.json" ||
        return "$EXIT_INTERNAL"

    status=$(
        jq -r '
            if .summary.errors > 0 then 4
            elif .summary.failed > 0 then 1
            else 0
            end
        ' "$WORK/report.json"
    ) || return "$EXIT_INTERNAL"

    return "$status"
}

capture_baseline() {
    local policy=$1
    local destination=$2
    local path
    local digest
    local mode
    local timestamp

    if [[ -e $destination || -L $destination ]]; then
        diagnostic ERROR "Baseline already exists"
        return "$EXIT_USAGE"
    fi

    jq -r '.rules | map(.path) | unique[]' "$policy" \
        > "$WORK/paths.txt" ||
        return "$EXIT_INTERNAL"

    : > "$WORK/resources.jsonl" ||
        return "$EXIT_INTERNAL"

    while IFS= read -r path
    do
        if ! resolve_resource "$path"; then
            diagnostic ERROR "Cannot baseline resource: $path"
            return "$EXIT_INTERNAL"
        fi

        digest=$(file_digest "$RESOURCE") ||
            return "$EXIT_INTERNAL"

        mode=$(stat -c '%a' -- "$RESOURCE") ||
            return "$EXIT_INTERNAL"

        printf -v mode '%04d' "$mode"

        jq -cn \
            --arg path "$path" \
            --arg digest "$digest" \
            --arg mode "$mode" \
            '{
                path: $path,
                sha256: $digest,
                mode: $mode
            }' >> "$WORK/resources.jsonl" ||
            return "$EXIT_INTERNAL"

    done < "$WORK/paths.txt"

    timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ') ||
        return "$EXIT_INTERNAL"

    jq -s \
        --arg timestamp "$timestamp" \
        --slurpfile policy "$policy" \
        '{
            schema_version: 1,
            policy_id: $policy[0].policy_id,
            created_at: $timestamp,
            resources: .
        }' "$WORK/resources.jsonl" \
        > "$WORK/baseline.json" ||
        return "$EXIT_INTERNAL"

    # Publish without overwriting an existing baseline.
    # The temporary file is created beside the destination.

    local temporary

    temporary=$(mktemp -- "${destination}.XXXXXXXX") ||
        return "$EXIT_RESOURCE"

    if ! cat "$WORK/baseline.json" > "$temporary"; then
        rm -f -- "$temporary"
        return "$EXIT_INTERNAL"
    fi

    if ! ln -T -- "$temporary" "$destination"; then
        rm -f -- "$temporary"
        return "$EXIT_RESOURCE"
    fi

    rm -f -- "$temporary" ||
        diagnostic WARNING "Temporary baseline cleanup failed"

    diagnostic INFO "Baseline created: $destination"
}

detect_drift() {
    local baseline=$1
    local record
    local path
    local expected_digest
    local expected_mode
    local current_digest
    local current_mode
    local resolution
    local state
    local reason
    local content_changed
    local mode_changed
    local status

    jq -c '.resources[]' "$baseline" \
        > "$WORK/baseline-resources.jsonl" ||
        return "$EXIT_INTERNAL"

    : > "$WORK/drift-results.jsonl" ||
        return "$EXIT_INTERNAL"

    while IFS= read -r record
    do
        path=$(jq -r '.path' <<< "$record") ||
            return "$EXIT_INTERNAL"

        expected_digest=$(jq -r '.sha256' <<< "$record") ||
            return "$EXIT_INTERNAL"

        expected_mode=$(jq -r '.mode' <<< "$record") ||
            return "$EXIT_INTERNAL"

        content_changed=null
        mode_changed=null

        resolve_resource "$path"
        resolution=$?

        case $resolution in
            1)
                state=DRIFT
                reason=resource_missing
                ;;

            2)
                state=ERROR
                reason=unsafe_or_unavailable_resource
                ;;

            0)
                if current_digest=$(file_digest "$RESOURCE") &&
                   current_mode=$(stat -c '%a' -- "$RESOURCE")
                then
                    printf -v current_mode '%04d' "$current_mode"

                    content_changed=false
                    mode_changed=false

                    [[ $current_digest == "$expected_digest" ]] ||
                        content_changed=true

                    [[ $current_mode == "$expected_mode" ]] ||
                        mode_changed=true

                    if [[ $content_changed == true ||
                          $mode_changed == true ]]; then
                        state=DRIFT
                        reason=baseline_difference
                    else
                        state=UNCHANGED
                        reason=baseline_match
                    fi
                else
                    state=ERROR
                    reason=resource_inspection_failed
                fi
                ;;
        esac

        jq -cn \
            --arg path "$path" \
            --arg state "$state" \
            --arg reason "$reason" \
            --argjson content "$content_changed" \
            --argjson mode "$mode_changed" \
            '{
                path: $path,
                state: $state,
                reason: $reason,
                content_changed: $content,
                mode_changed: $mode
            }' >> "$WORK/drift-results.jsonl" ||
            return "$EXIT_INTERNAL"

    done < "$WORK/baseline-resources.jsonl"

    jq -s \
        --slurpfile baseline "$baseline" \
        '{
            schema_version: 1,
            report_type: "drift",
            policy_id: $baseline[0].policy_id,
            baseline_created_at: $baseline[0].created_at,
            summary: {
                total: length,
                unchanged: (
                    map(select(.state == "UNCHANGED")) | length
                ),
                drifted: (
                    map(select(.state == "DRIFT")) | length
                ),
                errors: (
                    map(select(.state == "ERROR")) | length
                )
            },
            results: .
        }' "$WORK/drift-results.jsonl" \
        > "$WORK/drift-report.json" ||
        return "$EXIT_INTERNAL"

    cat "$WORK/drift-report.json" ||
        return "$EXIT_INTERNAL"

    status=$(
        jq -r '
            if .summary.errors > 0 then 4
            elif .summary.drifted > 0 then 1
            else 0
            end
        ' "$WORK/drift-report.json"
    ) || return "$EXIT_INTERNAL"

    return "$status"
}
