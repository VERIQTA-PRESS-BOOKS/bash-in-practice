#!/usr/bin/env bash

restore_backup() (
    local id=$1
    local destination_name=$2
    local destination
    local staging=

    trap '
        if [[ -n $staging ]]; then
            rm -rf -- "$staging"
        fi
    ' EXIT

    trap 'exit 130' INT
    trap 'exit 143' TERM

    if [[ ! $destination_name =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]{0,79}$ ]]; then
        fail "$EXIT_USAGE" "Invalid recovery directory name"
        exit "$?"
    fi

    destination="$RECOVERY/$destination_name"

    if [[ -e $destination || -L $destination ]]; then
        fail "$EXIT_USAGE" "Recovery destination already exists"
        exit "$?"
    fi

    verify_backup "$id" || exit "$?"

    staging=$(
        mktemp -d "$RECOVERY/.restore.XXXXXXXX"
    ) || exit "$EXIT_RESOURCE"

    log_event INFO "Restoring backup: $id" ||
        exit "$?"

    if ! tar -xzf "$REPOSITORY/$id/archive.tar.gz" \
        -C "$staging" \
        --no-same-owner \
        --no-same-permissions; then

        fail "$EXIT_INTEGRITY" "Recovery extraction failed"
        exit "$?"
    fi

    validate_restored_tree \
        "$staging" "$REPOSITORY/$id" ||
        exit "$?"

    mv -nT -- "$staging" "$destination" ||
        exit "$EXIT_INTERNAL"

    if [[ -d $staging ]]; then
        fail "$EXIT_INTERNAL" "Recovery publication failed"
        exit "$?"
    fi

    staging=

    log_event INFO "Recovery validated: $destination" ||
        exit "$?"

    printf '%s\n' "$destination"

    exit "$EXIT_OK"
)

recovery_drill() (
    local id=$1
    local workspace=
    local name
    local restored=
    local report
    local temporary=
    local started
    local finished
    local duration
    local status
    local result
    local recorded_at

    cleanup_drill() {
        if [[ -n $workspace ]]; then
            rm -rf -- "$workspace"
        fi

        if [[ -n $restored ]]; then
            rm -rf -- "$restored"
        fi

        if [[ -n $temporary ]]; then
            rm -f -- "$temporary"
        fi
    }

    trap cleanup_drill EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    require_backup "$id" || exit "$?"

    workspace=$(mktemp -d "$RECOVERY/.drill.XXXXXXXX") ||
        exit "$EXIT_RESOURCE"

    name="drill-${workspace##*.}"

    started=$SECONDS

    restored=$(restore_backup "$id" "$name")
    status=$?

    finished=$SECONDS
    duration=$((finished - started))

    if (( status == 0 )); then
        result=passed
    else
        result=failed
    fi

    recorded_at=$(date -u '+%Y-%m-%dT%H:%M:%SZ') ||
        exit "$EXIT_INTERNAL"

    temporary=$(mktemp "$EVIDENCE/.drill.XXXXXXXX") ||
        exit "$EXIT_RESOURCE"

    report="$EVIDENCE/$id-$name.json"

    jq -n \
        --arg backup_id "$id" \
        --arg result "$result" \
        --arg recorded_at "$recorded_at" \
        --argjson duration_seconds "$duration" \
        --argjson exit_status "$status" \
        '{
            schema_version: 1,
            backup_id: $backup_id,
            recovery_validation: $result,
            recorded_at: $recorded_at,
            duration_seconds: $duration_seconds,
            exit_status: $exit_status,
            application_functional_test: "not_performed"
        }' > "$temporary" ||
        exit "$EXIT_INTERNAL"

    mv -nT -- "$temporary" "$report" ||
        exit "$EXIT_INTERNAL"

    if [[ -e $temporary ]]; then
        exit "$EXIT_INTERNAL"
    fi

    temporary=

    printf '%s\n' "$report"

    exit "$status"
)
