#!/usr/bin/env bash

if (( $# != 1 )); then
    printf 'Usage: service-probe.sh SERVICE\n' >&2
    exit 2
fi

service=$1

if [[ ! $service =~ ^[A-Za-z0-9][A-Za-z0-9_.@-]*$ ]]; then
    printf 'Invalid service name\n' >&2
    exit 2
fi

if ! command -v systemctl >/dev/null 2>&1; then
    printf 'Service inspection unavailable\n' >&2
    exit 3
fi

state=$(systemctl is-active -- "$service")
status=$?

case "$status:$state" in
    0:active)
        printf 'HEALTHY\n'
        exit 0
        ;;

    3:inactive|3:failed)
        printf 'UNHEALTHY\n'
        exit 1
        ;;

    *)
        printf 'Service state could not be classified\n' >&2
        exit 3
        ;;
esac
