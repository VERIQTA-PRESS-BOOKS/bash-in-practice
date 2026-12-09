#!/usr/bin/env bash

check_processes() {
    local data
    local counts
    local zombies
    local blocked

    data=$(provider_processes) || {
        emit_unknown zombies host count \
            "Process snapshot unavailable"

        emit_unknown blocked host count \
            "Process snapshot unavailable"

        return
    }

    counts=$(
        awk '
            NF {
                state = substr($1, 1, 1)

                if (state !~ /^[RSDTtZXxIKWP]$/) {
                    invalid = 1
                    next
                }

                seen++

                if (state == "Z")
                    zombies++

                if (state == "D")
                    blocked++
            }

            END {
                if (invalid || seen == 0)
                    exit 1

                printf "%d %d\n",
                    zombies, blocked
            }
        ' <<< "$data"
    ) || {
        emit_unknown zombies host count \
            "Invalid process snapshot"

        emit_unknown blocked host count \
            "Invalid process snapshot"

        return
    }

    read -r zombies blocked <<< "$counts"

    evaluate_high zombies host "$zombies" \
        count "Zombie processes observed"

    evaluate_high blocked host "$blocked" \
        count "Uninterruptible processes observed"
}
