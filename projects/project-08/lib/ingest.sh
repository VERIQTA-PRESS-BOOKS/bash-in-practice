#!/usr/bin/env bash

read_log_file() {
    local file=$1

    case $file in
        *.gz)
            gzip -dc -- "$file"
            ;;
        *)
            cat -- "$file"
            ;;
    esac
}

ingest_logs() (
    set -o pipefail

    local destination=$1
    shift

    local file
    local temporary

    temporary=$(mktemp "$WORK_DIR/ingest.XXXXXXXX") ||
        exit "$EXIT_INTERNAL"

    trap 'rm -f -- "$temporary"' EXIT

    : > "$destination" ||
        exit "$EXIT_INTERNAL"

    for file in "$@"
    do
        if [[ ! -f $file || ! -r $file ]]; then
            diagnostic ERROR "Unreadable input: $file"
            exit "$EXIT_RESOURCE"
        fi

        if ! read_log_file "$file" |
            jq -Rnc \
                --arg source "$file" \
                -f "$APP_ROOT/lib/normalize.jq" \
                > "$temporary"
        then
            diagnostic ERROR \
                "Input processing failed: $file"

            exit "$EXIT_RESOURCE"
        fi

        cat -- "$temporary" >> "$destination" ||
            exit "$EXIT_INTERNAL"
    done

    exit "$EXIT_OK"
)

build_validation_report() {
    jq -s '
        {
            total_records: length,

            valid_records: (
                map(select(.valid)) | length
            ),

            rejected_records: (
                map(select(.valid | not)) | length
            ),

            rejections: (
                map(
                    select(.valid | not) |
                    {
                        source_file,
                        source_line,
                        reason
                    }
                )
            )
        }
    ' "$1"
}

extract_valid_records() {
    jq -c '
        select(.valid) |
        .record
    ' "$1"
}
