#!/usr/bin/env bash

set -e
set -o pipefail

if (( $# != 2 )); then
    printf 'Usage: %s LAB_DIRECTORY CLEAN_BACKUP\n' \
        "$0" >&2

    exit 2
fi

lab=$(readlink -f -- "$1")
template=$(readlink -f -- "$2")

project=$(dirname -- "$(dirname -- \
    "$(readlink -f -- "${BASH_SOURCE[0]}")")")

case $lab in
    "$project"/experiments/retention-lab.*)
        ;;
    *)
        printf 'Refusing non-laboratory destination\n' >&2
        exit 2
        ;;
esac

[[ -d $lab/repository && ! -L $lab/repository ]] ||
    exit 3

for age in 0 1 3 5 7 9 12 15
do
    epoch=$(date -u -d "$age days ago" +%s)

    timestamp=$(
        date -u -d "@$epoch" '+%Y%m%dT%H%M%SZ'
    )

    created_at=$(
        date -u -d "@$epoch" '+%Y-%m-%dT%H:%M:%SZ'
    )

    printf -v suffix 'LAB%05d' "$age"

    id="backup-$timestamp-$suffix"

    destination="$lab/repository/$id"

    [[ ! -e $destination ]] || exit 4

    cp -a -- "$template" "$destination"

    jq \
        --arg id "$id" \
        --arg created_at "$created_at" \
        --argjson epoch "$epoch" \
        '
        .backup_id = $id |
        .created_at = $created_at |
        .created_epoch = $epoch
        ' "$destination/metadata.json" \
        > "$destination/metadata.tmp"

    mv -- \
        "$destination/metadata.tmp" \
        "$destination/metadata.json"

    (
        cd -- "$destination"

        sha256sum \
            archive.tar.gz \
            files.sha256 \
            tree.list \
            metadata.json \
            > artifacts.sha256
    )

    printf 'Created fixture: %s age=%s days\n' \
        "$id" "$age"
done
