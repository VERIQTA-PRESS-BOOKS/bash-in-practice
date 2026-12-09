#!/usr/bin/env bash

valid_percentage() {
    local value=${1-}

    [[ $value =~ ^(0|[1-9][0-9]{0,2})$ ]] ||
        return 1

    (( value <= 100 ))
}

classify_capacity() {
    local usage=${1-}
    local warning=${2-}
    local critical=${3-}

    if ! valid_percentage "$usage" ||
       ! valid_percentage "$warning" ||
       ! valid_percentage "$critical"
    then
        printf 'Invalid percentage\n' >&2
        return 2
    fi

    if (( warning >= critical )); then
        printf 'Invalid threshold ordering\n' >&2
        return 2
    fi

    if (( usage >= critical )); then
        printf 'CRITICAL\n'
        return 1
    elif (( usage >= warning )); then
        printf 'WARNING\n'
        return 1
    fi

    printf 'OK\n'
    return 0
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    if (( $# != 3 )); then
        printf 'Usage: capacity.sh USAGE WARNING CRITICAL\n' >&2
        exit 2
    fi

    classify_capacity "$@"
    exit "$?"
fi
