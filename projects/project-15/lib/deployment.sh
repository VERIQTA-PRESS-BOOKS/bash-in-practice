#!/usr/bin/env bash

finish_report() {

    local outcome=$1
    local status=$2
    local candidate=${3:-}
    local previous=${4:-}
    local active
    local report

    active=$(current_version) || active=

    report=$(
        jq -n \
            --arg run "$(basename "$RUN_DIR")" \
            --arg time "$(timestamp)" \
            --arg outcome "$outcome" \
            --arg candidate "$candidate" \
            --arg previous "$previous" \
            --arg active "$active" \
            --argjson status "$status" '
            {
                schema_version: 1,
                run_id: $run,
                finished_at: $time,
                outcome: $outcome,
                candidate_version: (
                    if $candidate == ""
                    then null else $candidate end
                ),
                previous_version: (
                    if $previous == ""
                    then null else $previous end
                ),
                active_pointer: (
                    if $active == ""
                    then null else $active end
                ),
                exit_status: $status
            }
        '
    ) || return "$EXIT_INTERNAL"

    write_atomic "$RUN_DIR/report.json" "$report" ||
        return "$EXIT_INTERNAL"

    printf '%s\n' "$report"
}

record_transaction() {

    local candidate=$1
    local previous=$2
    local record

    record=$(
        jq -cn \
            --arg candidate "$candidate" \
            --arg previous "$previous" \
            --arg time "$(timestamp)" '
            {
                candidate: $candidate,
                previous: $previous,
                started_at: $time
            }
        '
    ) || return 1

    write_atomic "$STATE/transaction.json" "$record"
}

clear_transaction() {
    rm -f -- "$STATE/transaction.json"
}

restore_release() {

    local previous=$1

    event ROLLING_BACK \
        "Restoring previous release: ${previous:-none}" ||
        return 1

    stop_service || return 1

    if [[ -z $previous ]]; then

        if [[ -L "$RUNTIME/current" ]]; then
            rm -f -- "$RUNTIME/current" || return 1
        fi

        error "No previous release is available"
        return 1
    fi

    activate_release "$previous" || return 1

    start_service "$previous" || return 1

    verify_release "$previous" || return 1

    event ROLLED_BACK \
        "Recovery verified for release $previous"
}

deploy_release() {

    local archive=$1
    local checksum=$2
    local previous=
    local candidate
    local status

    if [[ -e "$STATE/transaction.json" ]]; then
        error "Unresolved deployment transaction"
        return "$EXIT_INTERNAL"
    fi

    if [[ -e "$RUNTIME/current" ||
          -L "$RUNTIME/current" ]]; then

        previous=$(current_version) ||
            return "$EXIT_INTERNAL"

        if ! verify_release "$previous"; then
            error "Existing release is not a verified baseline"

            finish_report \
                BASELINE_UNHEALTHY \
                "$EXIT_REJECTED" \
                "" "$previous" ||
                return "$EXIT_INTERNAL"

            return "$EXIT_REJECTED"
        fi
    fi

    event RECEIVED "Release artifact received" ||
        return "$EXIT_INTERNAL"

    prepare_release "$archive" "$checksum"
    status=$?

    if (( status != 0 )); then

        finish_report \
            ARTIFACT_REJECTED \
            "$status" \
            "" "$previous" ||
            return "$EXIT_INTERNAL"

        return "$status"
    fi

    candidate=$CANDIDATE_VERSION

    event STAGED "Release $candidate staged" ||
        return "$EXIT_INTERNAL"

    record_transaction "$candidate" "$previous" ||
        return "$EXIT_INTERNAL"

    if stop_service &&
       activate_release "$candidate" &&
       event ACTIVATED "Release $candidate activated" &&
       start_service "$candidate" &&
       verify_release "$candidate"
    then

        write_atomic "$STATE/last-good" "$candidate" ||
            return "$EXIT_INTERNAL"

        write_atomic "$STATE/previous-good" "$previous" ||
            return "$EXIT_INTERNAL"

        event COMMITTED \
            "Release $candidate verified" ||
            return "$EXIT_INTERNAL"

        finish_report \
            DEPLOYED \
            "$EXIT_OK" \
            "$candidate" "$previous" ||
            return "$EXIT_INTERNAL"

        clear_transaction || return "$EXIT_INTERNAL"

        return "$EXIT_OK"
    fi

    event CANDIDATE_FAILED \
        "Release $candidate failed deployment verification" ||
        return "$EXIT_INTERNAL"

    if restore_release "$previous"; then

        write_atomic "$STATE/last-good" "$previous" ||
            return "$EXIT_INTERNAL"

        finish_report \
            ROLLED_BACK \
            "$EXIT_ROLLED_BACK" \
            "$candidate" "$previous" ||
            return "$EXIT_INTERNAL"

        clear_transaction || return "$EXIT_INTERNAL"

        return "$EXIT_ROLLED_BACK"
    fi

    finish_report \
        RECOVERY_FAILED \
        "$EXIT_RECOVERY_FAILED" \
        "$candidate" "$previous" ||
        return "$EXIT_INTERNAL"

    return "$EXIT_RECOVERY_FAILED"
}

manual_rollback() {

    local previous
    local active

    if [[ -e "$STATE/transaction.json" ]]; then
        error "Unresolved deployment transaction"
        return "$EXIT_INTERNAL"
    fi

    [[ -r "$STATE/previous-good" ]] ||
        return "$EXIT_RESOURCE"

    IFS= read -r previous < "$STATE/previous-good" ||
        return "$EXIT_RESOURCE"

    valid_version "$previous" ||
        return "$EXIT_RESOURCE"

    active=$(current_version) ||
        return "$EXIT_RESOURCE"

    if [[ $active == "$previous" ]]; then
        error "Rollback target is already active"
        return "$EXIT_REJECTED"
    fi

    record_transaction "$previous" "$active" ||
        return "$EXIT_INTERNAL"

    if restore_release "$previous"; then

        write_atomic "$STATE/last-good" "$previous" ||
            return "$EXIT_INTERNAL"

        write_atomic "$STATE/previous-good" "$active" ||
            return "$EXIT_INTERNAL"

        finish_report \
            MANUAL_ROLLBACK \
            "$EXIT_OK" \
            "$previous" "$active" ||
            return "$EXIT_INTERNAL"

        clear_transaction || return "$EXIT_INTERNAL"

        return "$EXIT_OK"
    fi

    finish_report \
        RECOVERY_FAILED \
        "$EXIT_RECOVERY_FAILED" \
        "$previous" "$active" ||
        return "$EXIT_INTERNAL"

    return "$EXIT_RECOVERY_FAILED"
}
