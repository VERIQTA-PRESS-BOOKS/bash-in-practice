#!/usr/bin/env bash

set -o pipefail
umask 077

export LC_ALL=C
export TZ=UTC

for dependency in \
    jq awk hostname uname getconf df date timeout
do
    command -v "$dependency" >/dev/null 2>&1 || {
        printf 'Missing remote dependency: %s\n' \
            "$dependency" >&2

        exit 10
    }
done

bounded() {
    timeout \
        --signal=TERM \
        --kill-after=2s \
        5s \
        "$@"
}

number_or_null() {
    local value=${1-}

    if [[ $value =~ ^(0|[1-9][0-9]*)$ ]]; then
        printf '%s\n' "$value"
    else
        printf 'null\n'
    fi
}

string_or_null() {
    local value=${1-}

    if [[ -n $value ]]; then
        jq -cn --arg value "$value" '$value'
    else
        printf 'null\n'
    fi
}

collect_os_id() {
    [[ -r /etc/os-release ]] ||
        return 1

    bounded awk '
        /^ID=/ {
            sub(/^ID=/, "")
            gsub(/^"|"$/, "")
            gsub(/^\047|\047$/, "")

            if ($0 !~ /^[a-z0-9._-]+$/)
                exit 1

            print
            found++
        }

        END {
            if (found != 1)
                exit 1
        }
    ' /etc/os-release
}

collect_os_version() {
    [[ -r /etc/os-release ]] ||
        return 1

    bounded awk '
        /^VERSION_ID=/ {
            sub(/^VERSION_ID=/, "")
            gsub(/^"|"$/, "")
            gsub(/^\047|\047$/, "")
            print
            found++
        }

        END {
            if (found != 1)
                exit 1
        }
    ' /etc/os-release
}

collect_memory() {
    bounded awk '
        $1 == "MemTotal:" {
            if ($2 !~ /^[0-9]+$/ ||
                $2 <= 0 ||
                $3 != "kB")
                exit 1

            printf "%.0f\n", int($2 / 1024)

            found++
        }

        END {
            if (found != 1)
                exit 1
        }
    ' /proc/meminfo
}

collect_uptime() {
    bounded awk '
        NR == 1 {
            if ($1 !~ /^[0-9]+([.][0-9]+)?$/)
                exit 1

            printf "%.0f\n", int($1)

            found = 1
        }

        END {
            if (!found)
                exit 1
        }
    ' /proc/uptime
}

collect_root_filesystem() {
    local output
    local size used available percent

    output=$(
        bounded df \
            -B1 \
            --output=size,used,avail,pcent \
            -- /
    ) || return 1

    read -r size used available percent < <(
        awk 'NR == 2 {print}' <<< "$output"
    )

    percent=${percent%\%}

    for value in "$size" "$used" "$available" "$percent"
    do
        [[ $value =~ ^(0|[1-9][0-9]*)$ ]] ||
            return 1
    done

    jq -cn \
        --argjson size "$size" \
        --argjson used "$used" \
        --argjson available "$available" \
        --argjson percent "$percent" \
        '{
            size_bytes: $size,
            used_bytes: $used,
            available_bytes: $available,
            usage_percent: $percent
        }'
}

collect_services() {
    local output

    command -v systemctl >/dev/null 2>&1 ||
        return 1

    output=$(
        bounded systemctl list-units \
            --type=service \
            --all \
            --no-legend \
            --no-pager \
            --plain
    ) || return 1

    jq -Rn '
        [
            inputs |
            scan("\\S+")
        ]
    ' < /dev/null >/dev/null || return 1

    awk '
        NF >= 4 && $1 ~ /[.]service$/ {
            printf "%s\t%s\t%s\t%s\n",
                $1, $2, $3, $4
        }
    ' <<< "$output" |
        jq -Rn '
            [
                inputs |
                split("\t") |
                {
                    name: .[0],
                    load: .[1],
                    active: .[2],
                    sub: .[3]
                }
            ]
        '
}

hostname_value=$(bounded hostname) ||
    hostname_value=""

kernel_value=$(bounded uname -r) ||
    kernel_value=""

architecture_value=$(bounded uname -m) ||
    architecture_value=""

os_id=$(collect_os_id) ||
    os_id=""

os_version=$(collect_os_version) ||
    os_version=""

cpu_count=$(bounded getconf _NPROCESSORS_ONLN) ||
    cpu_count=""

memory_mib=$(collect_memory) ||
    memory_mib=""

uptime_seconds=$(collect_uptime) ||
    uptime_seconds=""

root_filesystem=$(collect_root_filesystem) ||
    root_filesystem=null

services=$(collect_services) ||
    services=null

collected_at=$(
    date -u '+%Y-%m-%dT%H:%M:%SZ'
) || exit 11

jq -cn \
    --arg collected_at "$collected_at" \
    --argjson hostname "$(string_or_null "$hostname_value")" \
    --argjson kernel "$(string_or_null "$kernel_value")" \
    --argjson architecture "$(string_or_null "$architecture_value")" \
    --argjson os_id "$(string_or_null "$os_id")" \
    --argjson os_version "$(string_or_null "$os_version")" \
    --argjson cpu "$(number_or_null "$cpu_count")" \
    --argjson memory "$(number_or_null "$memory_mib")" \
    --argjson uptime "$(number_or_null "$uptime_seconds")" \
    --argjson root "$root_filesystem" \
    --argjson services "$services" '
    {
        schema_version: 1,
        collected_at: $collected_at,
        hostname: $hostname,
        kernel: $kernel,
        architecture: $architecture,
        os: {
            id: $os_id,
            version: $os_version
        },
        logical_cpus: $cpu,
        memory_mib: $memory,
        uptime_seconds: $uptime,
        root_filesystem: $root,
        services: $services
    }
' || exit 12
