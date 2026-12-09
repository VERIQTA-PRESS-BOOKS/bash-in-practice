#!/usr/bin/env bash

generate_file_manifest() (
    set -o pipefail

    local directory=$1

    cd -- "$directory" || exit "$EXIT_RESOURCE"

    LC_ALL=C find . -type f -print0 |
        LC_ALL=C sort -z |
        while IFS= read -r -d '' file
        do
            sha256sum -- "$file" ||
                exit "$EXIT_INTERNAL"
        done
)

generate_tree_manifest() (
    set -o pipefail

    local directory=$1

    cd -- "$directory" || exit "$EXIT_RESOURCE"

    LC_ALL=C find . -printf '%y %p\0' |
        LC_ALL=C sort -z
)

validate_supported_tree() (
    set -o pipefail

    local directory=$1
    local unsupported

    unsupported=$(
        find "$directory" \
            ! -type f \
            ! -type d \
            -printf 'unsupported\n' \
            -quit
    ) || exit "$EXIT_RESOURCE"

    if [[ -n $unsupported ]]; then
        fail "$EXIT_USAGE" \
            "Source contains unsupported filesystem objects"

        exit "$?"
    fi
)

validate_restored_tree() (
    local restored=$1
    local backup_directory=$2
    local validation_directory

    validation_directory=$(mktemp -d) ||
        exit "$EXIT_INTERNAL"

    trap 'rm -rf -- "$validation_directory"' EXIT

    validate_supported_tree "$restored" ||
        exit "$?"

    generate_file_manifest "$restored" \
        > "$validation_directory/files.sha256" ||
        exit "$EXIT_INTERNAL"

    generate_tree_manifest "$restored" \
        > "$validation_directory/tree.list" ||
        exit "$EXIT_INTERNAL"

    if ! cmp -s \
        "$backup_directory/files.sha256" \
        "$validation_directory/files.sha256"; then

        fail "$EXIT_INTEGRITY" \
            "Restored file contents do not match manifest"

        exit "$?"
    fi

    if ! cmp -s \
        "$backup_directory/tree.list" \
        "$validation_directory/tree.list"; then

        fail "$EXIT_INTEGRITY" \
            "Restored directory inventory does not match"

        exit "$?"
    fi

    exit "$EXIT_OK"
)
