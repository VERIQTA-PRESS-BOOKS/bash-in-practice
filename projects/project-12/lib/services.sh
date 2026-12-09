#!/usr/bin/env bash

check_services() {
    local service
    local state

    local services_file="$RUN_WORK/services.list"

    jq -r '.services[]' "$POLICY" \
        > "$services_file" ||
        fatal 5 "Cannot read service policy"

    if [[ ! -s $services_file ]]; then
        emit_skipped service host state \
            "No services configured"

        return
    fi

    while IFS= read -r service
    do
        state=$(provider_service "$service") || {
            emit_unknown service "$service" state \
                "Service state unavailable"

            continue
        }

        case $state in
            active)
                emit_result service "$service" OK \
                    null state null null \
                    "Service is active"
                ;;

            inactive|failed)
                emit_result service "$service" CRITICAL \
                    null state null null \
                    "Service state: $state"
                ;;

            activating|deactivating|reloading|refreshing)
                emit_result service "$service" WARNING \
                    null state null null \
                    "Service transition: $state"
                ;;

            *)
                emit_unknown service "$service" state \
                    "Unrecognized service state"
                ;;
        esac

    done < "$services_file"
}
