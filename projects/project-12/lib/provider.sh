#!/usr/bin/env bash

bounded_command() {
    timeout \
        --signal=TERM \
        --kill-after=2s \
        "${COMMAND_TIMEOUT}s" \
        "$@"
}

provider_read() {
    local resource=$1
    local source_file

    if [[ $MODE == fixture ]]; then
        source_file="$FIXTURE_ROOT/$resource"
    else
        case $resource in
            cpu-first|cpu-second)
                source_file=/proc/stat
                ;;
            loadavg)
                source_file=/proc/loadavg
                ;;
            meminfo)
                source_file=/proc/meminfo
                ;;
            pressure-memory)
                source_file=/proc/pressure/memory
                ;;
            pressure-io)
                source_file=/proc/pressure/io
                ;;
            *)
                return 1
                ;;
        esac
    fi

    [[ -r $source_file ]] ||
        return 1

    bounded_command cat -- "$source_file"
}

provider_cpu_count() {
    if [[ $MODE == fixture ]]; then
        provider_read cpu-count
    else
        bounded_command getconf _NPROCESSORS_ONLN
    fi
}

provider_disk() {
    local path=$1
    local metric=$2

    if [[ $MODE == fixture ]]; then
        local file="$FIXTURE_ROOT/filesystems.json"

        [[ -r $file ]] ||
            return 1

        bounded_command jq -er \
            --arg path "$path" \
            --arg metric "$metric" \
            '.[$path][$metric] |
                select(type == "number")' \
            "$file"

        return "$?"
    fi

    local output
    local column

    case $metric in
        blocks)
            column=pcent
            ;;
        inodes)
            column=ipcent
            ;;
        *)
            return 1
            ;;
    esac

    output=$(
        bounded_command df \
            --output="$column" \
            -- "$path"
    ) || return 1

    awk '
        NR == 2 {
            sub(/%$/, "", $1)

            if ($1 !~ /^[0-9]+$/)
                exit 1

            print $1 + 0
            found = 1
        }

        END {
            if (!found || NR != 2)
                exit 1
        }
    ' <<< "$output"
}

provider_service() {
    local service=$1
    local output
    local status

    if [[ $MODE == fixture ]]; then
        bounded_command jq -er \
            --arg service "$service" \
            '.[$service] |
                select(type == "string")' \
            "$FIXTURE_ROOT/services.json"

        return "$?"
    fi

    command -v systemctl >/dev/null 2>&1 ||
        return 1

    output=$(
        bounded_command systemctl \
            show \
            --no-pager \
            --property=LoadState \
            --property=ActiveState \
            -- "$service"
    )

    status=$?

    (( status == 0 )) ||
        return 1

    awk -F= '
        $1 == "LoadState" {
            load = $2
        }

        $1 == "ActiveState" {
            active = $2
        }

        END {
            if (load != "loaded" || active == "")
                exit 1

            print active
        }
    ' <<< "$output"
}

provider_processes() {
    if [[ $MODE == fixture ]]; then
        provider_read processes
    else
        bounded_command ps -eo stat=
    fi
}

provider_hostname() {
    if [[ $MODE == fixture ]]; then
        provider_read hostname
    else
        bounded_command hostname
    fi
}

provider_kernel() {
    if [[ $MODE == fixture ]]; then
        provider_read kernel
    else
        bounded_command uname -r
    fi
}
