#!/usr/bin/env bash

create_backup() (
    local timestamp
    local staging=
    local validation=
    local id
    local suffix
    local created_epoch
    local created_at
    local archive_bytes
    local file_count
    local source_count_file

    cleanup_backup() {
        if [[ -n $validation ]]; then
            rm -rf -- "$validation"
        fi

        if [[ -n $staging ]]; then
            rm -rf -- "$staging"
        fi
    }

    trap cleanup_backup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    if [[ ! -d $SOURCE_DIR || -L $SOURCE_DIR ]]; then
        fail "$EXIT_RESOURCE" "Source directory unavailable"
        exit "$?"
    fi

    validate_supported_tree "$SOURCE_DIR" ||
        exit "$?"

    timestamp=$(date -u '+%Y%m%dT%H%M%SZ') ||
        exit "$EXIT_INTERNAL"

    staging=$(
        mktemp -d \
            "$REPOSITORY/.staging-$timestamp-XXXXXXXX"
    ) || exit "$EXIT_RESOURCE"

    suffix=${staging##*-}
    id="backup-$timestamp-$suffix"

    log_event INFO "Creating backup: $id" ||
        exit "$?"

    generate_file_manifest "$SOURCE_DIR" \
        > "$staging/files.sha256" ||
        exit "$EXIT_INTERNAL"

    generate_tree_manifest "$SOURCE_DIR" \
        > "$staging/tree.list" ||
        exit "$EXIT_INTERNAL"

    if ! tar -czf "$staging/archive.tar.gz" \
        -C "$SOURCE_DIR" .; then

        fail "$EXIT_INTERNAL" "Archive creation failed"
        exit "$?"
    fi

    gzip -t "$staging/archive.tar.gz" ||
        exit "$EXIT_INTEGRITY"

    validation=$(mktemp -d "$RECOVERY/.capture-check.XXXXXXXX") ||
        exit "$EXIT_RESOURCE"

    if ! tar -xzf "$staging/archive.tar.gz" \
        -C "$validation" \
        --no-same-owner \
        --no-same-permissions; then

        fail "$EXIT_INTEGRITY" "Archive extraction failed"
        exit "$?"
    fi

    validate_restored_tree "$validation" "$staging" ||
        exit "$?"

    # Check whether the source changed during capture.

    generate_file_manifest "$SOURCE_DIR" \
        > "$validation/.source-files-check" ||
        exit "$EXIT_INTERNAL"

    generate_tree_manifest "$SOURCE_DIR" \
        > "$validation/.source-tree-check" ||
        exit "$EXIT_INTERNAL"

    if ! cmp -s \
        "$staging/files.sha256" \
        "$validation/.source-files-check"; then

        fail "$EXIT_INTEGRITY" \
            "Source file contents changed during backup"

        exit "$?"
    fi

    if ! cmp -s \
        "$staging/tree.list" \
        "$validation/.source-tree-check"; then

        fail "$EXIT_INTEGRITY" \
            "Source directory structure changed during backup"

        exit "$?"
    fi

    created_epoch=$(date +%s) ||
        exit "$EXIT_INTERNAL"

    created_at=$(
        date -u -d "@$created_epoch" \
            '+%Y-%m-%dT%H:%M:%SZ'
    ) || exit "$EXIT_INTERNAL"

    archive_bytes=$(
        stat -c '%s' "$staging/archive.tar.gz"
    ) || exit "$EXIT_INTERNAL"

    source_count_file="$validation/.file-count"

    find "$SOURCE_DIR" -type f -printf '1\n' \
        > "$source_count_file" ||
        exit "$EXIT_INTERNAL"

    file_count=0

    while IFS= read -r _
    do
        file_count=$((file_count + 1))
    done < "$source_count_file"

    jq -n \
        --arg backup_id "$id" \
        --arg source "$SOURCE_DIR" \
        --arg created_at "$created_at" \
        --argjson created_epoch "$created_epoch" \
        --argjson archive_bytes "$archive_bytes" \
        --argjson file_count "$file_count" \
        '{
            schema_version: 1,
            backup_id: $backup_id,
            source: $source,
            created_at: $created_at,
            created_epoch: $created_epoch,
            archive_bytes: $archive_bytes,
            file_count: $file_count,
            capture_validation: "passed"
        }' > "$staging/metadata.json" ||
        exit "$EXIT_INTERNAL"

    (
        cd -- "$staging" || exit 1

        sha256sum \
            archive.tar.gz \
            files.sha256 \
            tree.list \
            metadata.json \
            > artifacts.sha256
    ) || exit "$EXIT_INTERNAL"

    if [[ -e $REPOSITORY/$id ||
          -L $REPOSITORY/$id ]]; then

        fail "$EXIT_INTERNAL" "Backup identifier collision"
        exit "$?"
    fi

    mv -nT -- "$staging" "$REPOSITORY/$id" ||
        exit "$EXIT_INTERNAL"

    if [[ -d $staging ]]; then
        fail "$EXIT_INTERNAL" "Backup publication failed"
        exit "$?"
    fi

    staging=

    log_event INFO "Backup published: $id" ||
        exit "$?"

    printf '%s\n' "$id"

    exit "$EXIT_OK"
)
