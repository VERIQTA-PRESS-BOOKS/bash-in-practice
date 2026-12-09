#!/usr/bin/env bash

prune_backups() (
    set -o pipefail

    local apply=$1
    local now
    local cutoff
    local inventory
    local id
    local directory
    local created
    local position=0
    local removed=0
    local eligible=0

    local -a records=()
    local -a sorted_records=()

    now=$(date +%s) ||
        exit "$EXIT_INTERNAL"

    cutoff=$((now - RETENTION_DAYS * 86400))

    inventory=$(backup_inventory) ||
        exit "$EXIT_INTERNAL"

    if [[ -z $inventory ]]; then
        printf 'No completed backups found\n'
        exit "$EXIT_OK"
    fi

    while IFS= read -r id
    do
        directory="$REPOSITORY/$id"

        # Abort retention if a backup cannot be verified.

        verify_backup "$id" || exit "$?"

        created=$(
            jq -er '
                .created_epoch |
                select(
                    type == "number" and
                    . >= 0 and
                    . == floor
                )
            ' "$directory/metadata.json"
        ) || exit "$EXIT_INTEGRITY"

        if [[ ! $created =~ ^(0|[1-9][0-9]{0,11})$ ]]; then
            exit "$EXIT_INTEGRITY"
        fi

        if (( created > now )); then
            fail "$EXIT_INTEGRITY" \
                "Backup timestamp is in the future: $id"

            exit "$?"
        fi

        records+=("$created $id")

    done <<< "$inventory"

    inventory=$(
        printf '%s\n' "${records[@]}" |
            LC_ALL=C sort -k1,1nr -k2,2r
    ) || exit "$EXIT_INTERNAL"

    mapfile -t sorted_records <<< "$inventory"

    for record in "${sorted_records[@]}"
    do
        created=${record%% *}
        id=${record#* }

        position=$((position + 1))

        if (( position <= MIN_BACKUPS )); then
            printf 'PRESERVE minimum-count %s\n' "$id"
            continue
        fi

        if (( created > cutoff )); then
            printf 'PRESERVE within-retention %s\n' "$id"
            continue
        fi

        eligible=$((eligible + 1))

        if (( apply == 0 )); then
            printf 'WOULD REMOVE %s\n' "$id"
            continue
        fi

        require_backup "$id" || exit "$?"

        directory="$REPOSITORY/$id"

        log_event INFO "Removing expired backup: $id" ||
            exit "$?"

        rm -rf -- "$directory" ||
            exit "$EXIT_INTERNAL"

        if [[ -e $directory || -L $directory ]]; then
            exit "$EXIT_INTERNAL"
        fi

        removed=$((removed + 1))

        printf 'REMOVED %s\n' "$id"
    done

    printf 'Eligible: %s\nRemoved: %s\n' \
        "$eligible" "$removed"
)
