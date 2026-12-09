#!/usr/bin/env bash

readonly EXIT_OK=0
readonly EXIT_VIOLATION=1
readonly EXIT_USAGE=2
readonly EXIT_RESOURCE=3
readonly EXIT_INTERNAL=4

diagnostic() {
    local level=$1
    shift

    printf '[%s] %s: %s\n' \
        "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
        "$level" \
        "$*" >&2
}

require_dependencies() {
    local command

    for command in \
        jq stat sha256sum realpath date \
        mktemp mkdir mv cat rm chmod dirname
    do
        if ! command -v "$command" >/dev/null 2>&1; then
            diagnostic ERROR "Missing dependency: $command"
            return "$EXIT_RESOURCE"
        fi
    done
}

single_json_document() {
    jq -es 'length == 1' -- "$1" >/dev/null 2>&1
}

validate_document() {
    local document=$1
    local filter=$2

    if [[ ! -f $document || ! -r $document ]]; then
        diagnostic ERROR "Unavailable document: $document"
        return "$EXIT_RESOURCE"
    fi

    if ! single_json_document "$document"; then
        diagnostic ERROR "Invalid JSON document: $document"
        return "$EXIT_USAGE"
    fi

    if ! jq -e -f "$filter" -- "$document" >/dev/null; then
        diagnostic ERROR "Schema validation failed: $document"
        return "$EXIT_USAGE"
    fi
}

initialize_root() {
    local supplied_root=$1

    [[ -d $supplied_root && -x $supplied_root ]] ||
        return "$EXIT_RESOURCE"

    ROOT=$(realpath -e -- "$supplied_root") ||
        return "$EXIT_RESOURCE"

    if [[ $ROOT == / ]]; then
        diagnostic ERROR "Whole-system root inspection is disabled"
        return "$EXIT_USAGE"
    fi
}

resolve_resource() {
    local relative=$1
    local component
    local current=$ROOT
    local canonical

    local -a components=()

    [[ $relative =~ ^[A-Za-z0-9._/-]+$ ]] ||
        return 2

    IFS=/ read -r -a components <<< "$relative"

    for component in "${components[@]}"
    do
        case $component in
            ''|.|..)
                return 2
                ;;
        esac

        current="$current/$component"

        [[ ! -L $current ]] ||
            return 2

        if [[ ! -e $current ]]; then
            # A non-searchable parent makes absence uncertain.
            [[ -x ${current%/*} ]] ||
                return 2

            return 1
        fi
    done

    canonical=$(realpath -e -- "$current") ||
        return 2

    [[ $canonical == "$ROOT/"* ]] ||
        return 2

    [[ -f $canonical ]] ||
        return 2

    RESOURCE=$canonical
}

file_digest() {
    local result

    result=$(sha256sum < "$1") ||
        return 1

    printf '%s\n' "${result%% *}"
}

publish_json() {
    local source=$1
    local destination=$2
    local temporary

    temporary=$(mktemp -- "${destination}.XXXXXXXX") ||
        return 1

    if ! cat -- "$source" > "$temporary"; then
        rm -f -- "$temporary"
        return 1
    fi

    if ! mv -T -- "$temporary" "$destination"; then
        rm -f -- "$temporary"
        return 1
    fi
}
