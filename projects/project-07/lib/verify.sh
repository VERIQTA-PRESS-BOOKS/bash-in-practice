#!/usr/bin/env bash

verify_backup() (
    local id=$1
    local directory
    local artifact
    local calculated

    require_backup "$id" || exit "$?"

    directory="$REPOSITORY/$id"

    for artifact in \
        archive.tar.gz \
        files.sha256 \
        tree.list \
        metadata.json \
        artifacts.sha256
    do
        if [[ ! -f $directory/$artifact ||
              -L $directory/$artifact ||
              ! -r $directory/$artifact ]]; then

            fail "$EXIT_INTEGRITY" \
                "Missing or invalid artifact: $artifact"

            exit "$?"
        fi
    done

    calculated=$(mktemp) ||
        exit "$EXIT_INTERNAL"

    trap 'rm -f -- "$calculated"' EXIT

    (
        cd -- "$directory" || exit 1

        sha256sum \
            archive.tar.gz \
            files.sha256 \
            tree.list \
            metadata.json
    ) > "$calculated" ||
        exit "$EXIT_INTERNAL"

    if ! cmp -s \
        "$directory/artifacts.sha256" \
        "$calculated"; then

        fail "$EXIT_INTEGRITY" \
            "Backup artifact checksum mismatch: $id"

        exit "$?"
    fi

    if ! jq -e \
        --arg id "$id" \
        '
        .schema_version == 1 and
        .backup_id == $id and
        .capture_validation == "passed" and
        (.created_epoch | type == "number") and
        (.file_count | type == "number") and
        (.archive_bytes | type == "number")
        ' "$directory/metadata.json" >/dev/null; then

        fail "$EXIT_INTEGRITY" "Invalid backup metadata"
        exit "$?"
    fi

    if ! gzip -t "$directory/archive.tar.gz"; then
        fail "$EXIT_INTEGRITY" "Invalid compressed stream"
        exit "$?"
    fi

    if ! tar -tzf "$directory/archive.tar.gz" >/dev/null; then
        fail "$EXIT_INTEGRITY" "Invalid archive structure"
        exit "$?"
    fi

    log_event INFO "Backup integrity verified: $id" ||
        exit "$?"

    exit "$EXIT_OK"
)
