#!/usr/bin/env bash

pressure_avg10() {
    awk '
        $1 == "some" {
            lines++

            for (i = 2; i <= NF; i++) {
                if ($i ~ /^avg10=/) {
                    split($i, parts, "=")

                    if (parts[2] !~ /^[0-9]+([.][0-9]+)?$/ ||
                        parts[2] < 0 ||
                        parts[2] > 100) {
                        invalid = 1
                        continue
                    }

                    value = parts[2]
                    found++
                }
            }
        }

        END {
            if (invalid || lines != 1 || found != 1)
                exit 1

            printf "%.2f\n", value
        }
    '
}

check_pressure() {
    local resource
    local id
    local data
    local value
    local enabled

    enabled=$(
        jq -r '.pressure_enabled' "$POLICY"
    ) || fatal 5 "Cannot read pressure policy"

    for resource in memory io
    do
        id="${resource}_pressure"

        if [[ $enabled == false ]]; then
            emit_skipped "$id" host percent \
                "Pressure assessment disabled"

            continue
        fi

        data=$(provider_read "pressure-$resource") || {
            emit_unknown "$id" host percent \
                "Pressure information unavailable"

            continue
        }

        value=$(
            pressure_avg10 <<< "$data"
        ) || {
            emit_unknown "$id" host percent \
                "Invalid pressure measurement"

            continue
        }

        evaluate_high "$id" host "$value" \
            percent "Resource pressure some avg10"

    done
}
