#!/usr/bin/env bash

inspect_server() {
    local record=$1

    local id host port user
    local directory
    local started finished
    local transport_status collection_state

    id=$(jq -er '.id' <<< "$record") ||
        return 1

    host=$(jq -er '.host' <<< "$record") ||
        return 1

    port=$(jq -er '.port' <<< "$record") ||
        return 1

    user=$(jq -er '.user' <<< "$record") ||
        return 1

    directory="$RUN_DIR/hosts/$id"

    mkdir -- "$directory" ||
        return 1

    started=$(utc_now) ||
        return 1

    if [[ $MODE == fixture ]]; then
        collect_fixture \
            "$id" \
            "$directory/stdout.json" \
            "$directory/stderr.log"
    else
        collect_live \
            "$host" "$port" "$user" \
            "$directory/stdout.json" \
            "$directory/stderr.log"
    fi

    transport_status=$?

    printf '%s\n' "$transport_status" \
        > "$directory/exit-status" ||
        return 1

    collection_state=$(
        classify_transport "$transport_status"
    ) || return 1

    if [[ $collection_state == COLLECTED ]]; then
        if ! validate_response \
            "$directory/stdout.json"
        then
            collection_state=INVALID_RESPONSE
        fi
    fi

    if [[ $collection_state == COLLECTED ]]; then
        cp -- \
            "$directory/stdout.json" \
            "$directory/inventory.json" ||
            return 1

        if ! evaluate_inventory \
            "$directory/inventory.json" \
            > "$directory/audit.json"
        then
            collection_state=INTERNAL_ERROR
        fi
    fi

    if [[ $collection_state != COLLECTED ]]; then
        printf 'null\n' \
            > "$directory/inventory.json" ||
            return 1

        printf '%s\n' \
            '{"state":"NOT_EVALUATED","complete":false,"findings":[]}' \
            > "$directory/audit.json" ||
            return 1
    fi

    finished=$(utc_now) ||
        return 1

    jq -n \
        --argjson server "$record" \
        --arg mode "$MODE" \
        --arg started "$started" \
        --arg finished "$finished" \
        --arg collection "$collection_state" \
        --argjson status "$transport_status" \
        --slurpfile inventory "$directory/inventory.json" \
        --slurpfile audit "$directory/audit.json" '
        {
            server: $server,
            mode: $mode,
            started_at: $started,
            finished_at: $finished,

            collection: {
                state: $collection,
                exit_status: $status
            },

            inventory: $inventory[0],
            audit: $audit[0]
        }
    ' > "$directory/result.json.tmp" ||
        return 1

    mv -- \
        "$directory/result.json.tmp" \
        "$directory/result.json" ||
        return 1
}
