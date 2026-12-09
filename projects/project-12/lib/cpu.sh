#!/usr/bin/env bash

cpu_counters() {
    awk '
        $1 == "cpu" {
            if (NF < 9)
                exit 1

            for (i = 2; i <= 9; i++) {
                if ($i !~ /^[0-9]+$/)
                    exit 1

                total += $i
            }

            idle = $5 + $6

            printf "%.0f %.0f\n", total, idle

            found = 1
            exit
        }

        END {
            if (!found)
                exit 1
        }
    '
}

check_cpu() {
    local first
    local second
    local first_counters
    local second_counters

    local total1 idle1 total2 idle2
    local utilization

    first=$(provider_read cpu-first) || {
        emit_unknown cpu host percent \
            "First CPU sample unavailable"
        return
    }

    if [[ $MODE == live ]]; then
        sleep "$CPU_SAMPLE_SECONDS" || {
            emit_unknown cpu host percent \
                "CPU sampling interval interrupted"
            return
        }
    fi

    second=$(provider_read cpu-second) || {
        emit_unknown cpu host percent \
            "Second CPU sample unavailable"
        return
    }

    first_counters=$(
        cpu_counters <<< "$first"
    ) || {
        emit_unknown cpu host percent \
            "Invalid first CPU sample"
        return
    }

    second_counters=$(
        cpu_counters <<< "$second"
    ) || {
        emit_unknown cpu host percent \
            "Invalid second CPU sample"
        return
    }

    read -r total1 idle1 <<< "$first_counters"
    read -r total2 idle2 <<< "$second_counters"

    utilization=$(
        awk \
            -v t1="$total1" \
            -v t2="$total2" \
            -v i1="$idle1" \
            -v i2="$idle2" '
            BEGIN {
                total = t2 - t1
                idle = i2 - i1

                if (total <= 0 ||
                    idle < 0 ||
                    idle > total)
                    exit 1

                printf "%.2f\n",
                    100 * (total - idle) / total
            }
        '
    ) || {
        emit_unknown cpu host percent \
            "Invalid CPU counter differences"
        return
    }

    evaluate_high cpu host "$utilization" \
        percent "Sampled CPU utilization"
}

check_load() {
    local load_data
    local cpu_count
    local load1
    local normalized

    load_data=$(provider_read loadavg) || {
        emit_unknown load host ratio \
            "Load average unavailable"
        return
    }

    cpu_count=$(provider_cpu_count) || {
        emit_unknown load host ratio \
            "Online CPU count unavailable"
        return
    }

    read -r load1 _ <<< "$load_data"

    if ! is_number "$load1" ||
       [[ ! $cpu_count =~ ^[1-9][0-9]*$ ]]
    then
        emit_unknown load host ratio \
            "Invalid load or CPU count"
        return
    fi

    normalized=$(
        awk \
            -v load_average="$load1" \
            -v cpus="$cpu_count" '
            BEGIN {
                printf "%.4f\n", load_average / cpus
            }
        '
    ) || {
        emit_unknown load host ratio \
            "Cannot normalize load average"
        return
    }

    evaluate_high load host "$normalized" \
        ratio "One-minute load per online CPU"
}
