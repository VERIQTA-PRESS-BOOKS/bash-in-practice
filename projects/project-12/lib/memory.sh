#!/usr/bin/env bash

memory_field() {
    local key=$1

    awk -v key="$key:" '
        $1 == key {
            if ($2 !~ /^[0-9]+$/ || $3 != "kB")
                exit 1

            value = $2
            count++
        }

        END {
            if (count != 1)
                exit 1

            print value
        }
    '
}

used_percentage() {
    local total=$1
    local available=$2

    awk \
        -v total="$total" \
        -v available="$available" '
        BEGIN {
            if (total <= 0 ||
                available < 0 ||
                available > total)
                exit 1

            printf "%.2f\n",
                100 * (total - available) / total
        }
    '
}

check_memory() {
    local data
    local total
    local available
    local usage

    local swap_total
    local swap_free
    local swap_usage

    data=$(provider_read meminfo) || {
        emit_unknown memory host percent \
            "Memory information unavailable"

        emit_unknown swap host percent \
            "Swap information unavailable"

        return
    }

    if total=$(memory_field MemTotal <<< "$data") &&
       available=$(memory_field MemAvailable <<< "$data") &&
       usage=$(used_percentage "$total" "$available")
    then
        evaluate_high memory host "$usage" \
            percent "Estimated unavailable memory"
    else
        emit_unknown memory host percent \
            "Invalid or incomplete memory information"
    fi

    if ! swap_total=$(
        memory_field SwapTotal <<< "$data"
    ) ||
       ! swap_free=$(
        memory_field SwapFree <<< "$data"
    )
    then
        emit_unknown swap host percent \
            "Invalid or incomplete swap information"

        return
    fi

    if [[ $swap_total == 0 ]]; then
        if [[ $swap_free == 0 ]]; then
            emit_skipped swap host percent \
                "Swap is not configured"
        else
            emit_unknown swap host percent \
                "Inconsistent swap counters"
        fi

        return
    fi

    swap_usage=$(
        used_percentage "$swap_total" "$swap_free"
    ) || {
        emit_unknown swap host percent \
            "Invalid swap counter relationship"
        return
    }

    evaluate_high swap host "$swap_usage" \
        percent "Allocated swap utilization"
}
