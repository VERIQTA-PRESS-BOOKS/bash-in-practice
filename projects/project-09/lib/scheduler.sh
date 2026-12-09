#!/usr/bin/env bash

declare -a TASK_IDS=()

declare -A PID_TASK=()
declare -A TASK_STARTED=()

NEXT_TASK=0
STOP_LAUNCHING=0
CANCEL_SIGNAL=0
PEAK_ACTIVE=0

request_cancel() {
    CANCEL_SIGNAL=$1
    STOP_LAUNCHING=1
}

record_event() {
    local task=$1
    local state=$2
    local timestamp

    timestamp=$(epoch_ms) || return 1

    jq -cn \
        --arg task "$task" \
        --arg state "$state" \
        --argjson timestamp "$timestamp" \
        '{
            task_id: $task,
            state: $state,
            timestamp_ms: $timestamp
        }' >> "$RUN_DIR/events.jsonl"
}

prepare_tasks() {
    local id
    local directory

    jq -r '.tasks[].id' \
        "$RUN_DIR/manifest.json" \
        > "$RUN_DIR/task-ids.txt" ||
        return 1

    mapfile -t TASK_IDS \
        < "$RUN_DIR/task-ids.txt"

    for id in "${TASK_IDS[@]}"
    do
        directory="$RUN_DIR/tasks/$id"

        mkdir -p -- "$directory" ||
            return 1

        jq \
            --arg id "$id" \
            '.tasks[] | select(.id == $id)' \
            "$RUN_DIR/manifest.json" \
            > "$directory/task.json" ||
            return 1

        jq -j \
            '.command[] | ., "\u0000"' \
            "$directory/task.json" \
            > "$directory/argv.bin" ||
            return 1

        : > "$directory/stdout.log" ||
            return 1

        : > "$directory/stderr.log" ||
            return 1

        record_event "$id" pending ||
            return 1
    done
}

write_result() {
    local id=$1
    local state=$2
    local status=$3
    local reason=$4

    local directory
    local started
    local ended
    local duration

    directory="$RUN_DIR/tasks/$id"

    started=${TASK_STARTED[$id]:-null}
    ended=$(epoch_ms) || return 1
    duration=null

    if [[ $started != null ]]; then
        duration=$((ended - started))

        if (( duration < 0 )); then
            duration=null
        fi
    fi

    jq -n \
        --arg id "$id" \
        --arg state "$state" \
        --arg reason "$reason" \
        --argjson status "$status" \
        --argjson started "$started" \
        --argjson ended "$ended" \
        --argjson duration "$duration" \
        '{
            id: $id,
            state: $state,
            exit_status: $status,
            reason: $reason,
            started_ms: $started,
            recorded_ms: $ended,
            duration_ms: $duration,
            stdout: ("tasks/" + $id + "/stdout.log"),
            stderr: ("tasks/" + $id + "/stderr.log")
        }' > "$directory/.result.tmp" ||
        return 1

    mv -T -- \
        "$directory/.result.tmp" \
        "$directory/result.json" ||
        return 1

    record_event "$id" "$state"
}

launch_task() {
    local id=$1
    local directory
    local limit
    local pid
    local active

    local -a argv=()

    directory="$RUN_DIR/tasks/$id"

    mapfile -d '' -t argv \
        < "$directory/argv.bin" ||
        return 1

    (( ${#argv[@]} > 0 )) ||
        return 1

    limit=$(
        jq -er '.timeout_seconds' \
            "$directory/task.json"
    ) || return 1

    TASK_STARTED[$id]=$(epoch_ms) ||
        return 1

    record_event "$id" running ||
        return 1

    timeout \
        --signal=TERM \
        --kill-after=2s \
        "${limit}s" \
        "${argv[@]}" \
        < /dev/null \
        > "$directory/stdout.log" \
        2> "$directory/stderr.log" &

    pid=$!

    PID_TASK[$pid]=$id

    active=${#PID_TASK[@]}

    if (( active > PEAK_ACTIVE )); then
        PEAK_ACTIVE=$active
    fi

    diagnostic INFO \
        "Started task=$id pid=$pid active=$active"
}

collect_task() {
    local pid=$1
    local status=$2
    local id
    local state
    local reason

    id=${PID_TASK[$pid]}

    unset 'PID_TASK[$pid]'

    case $status in
        0)
            state=succeeded
            reason=command_completed
            ;;

        124)
            state=timed_out
            reason=timeout_status_124
            ;;

        125|126|127)
            state=execution_error
            reason=execution_status_"$status"
            ;;

        *)
            state=failed
            reason=nonzero_exit_status
            ;;
    esac

    write_result \
        "$id" "$state" "$status" "$reason" ||
        return 1

    diagnostic INFO \
        "Finished task=$id state=$state status=$status"

    if [[ $state != succeeded &&
          $POLICY == fail-fast ]]; then

        STOP_LAUNCHING=1
    fi
}

reap_next_task() {
    local completed_pid
    local status
    local pid

    unset completed_pid

    wait -n -p completed_pid \
        "${!PID_TASK[@]}"

    status=$?

    if [[ -n ${completed_pid-} &&
          -n ${PID_TASK[$completed_pid]+present} ]]; then

        collect_task "$completed_pid" "$status"
        return "$?"
    fi

    if (( CANCEL_SIGNAL != 0 )); then
        return 0
    fi

    # A very short-lived child may already have
    # completed before wait -n selects it.
    # Explicit wait retrieves its retained status.

    for pid in "${!PID_TASK[@]}"
    do
        wait "$pid"
        status=$?

        if (( CANCEL_SIGNAL != 0 )); then
            return 0
        fi

        collect_task "$pid" "$status"
        return "$?"
    done

    return 1
}

cancel_active_tasks() {
    local pid
    local id
    local status
    local failed=0

    local -a active_pids=(
        "${!PID_TASK[@]}"
    )

    for pid in "${active_pids[@]}"
    do
        kill -TERM "$pid" 2>/dev/null || :
    done

    if (( ${#active_pids[@]} > 0 )); then
        sleep 3
    fi

    for pid in "${active_pids[@]}"
    do
        if kill -0 "$pid" 2>/dev/null; then
            kill -KILL -- "-$pid" 2>/dev/null || :
            kill -KILL "$pid" 2>/dev/null || :
        fi
    done

    for pid in "${active_pids[@]}"
    do
        id=${PID_TASK[$pid]}

        wait "$pid"
        status=$?

        unset 'PID_TASK[$pid]'

        write_result \
            "$id" cancelled "$status" \
            manager_cancellation ||
            failed=1
    done

    return "$failed"
}

mark_pending_tasks() {
    local reason=$1
    local id

    while (( NEXT_TASK < ${#TASK_IDS[@]} ))
    do
        id=${TASK_IDS[$NEXT_TASK]}

        write_result \
            "$id" skipped null "$reason" ||
            return 1

        NEXT_TASK=$((NEXT_TASK + 1))
    done
}

run_scheduler() {
    local id

    while (( NEXT_TASK < ${#TASK_IDS[@]} ||
             ${#PID_TASK[@]} > 0 ))
    do
        if (( CANCEL_SIGNAL != 0 )); then
            cancel_active_tasks ||
                return 1

            mark_pending_tasks manager_cancellation ||
                return 1

            return 0
        fi

        while (( STOP_LAUNCHING == 0 &&
                 CANCEL_SIGNAL == 0 &&
                 NEXT_TASK < ${#TASK_IDS[@]} &&
                 ${#PID_TASK[@]} < MAX_JOBS ))
        do
            id=${TASK_IDS[$NEXT_TASK]}

            launch_task "$id" ||
                return 1

            NEXT_TASK=$((NEXT_TASK + 1))
        done

        if (( CANCEL_SIGNAL != 0 )); then
            continue
        fi

        if (( ${#PID_TASK[@]} > 0 )); then
            reap_next_task ||
                return 1
        elif (( STOP_LAUNCHING != 0 )); then
            mark_pending_tasks fail_fast_policy ||
                return 1
        fi
    done
}

build_report() {
    local finished
    local duration

    local -a results=()
    local id

    finished=$(epoch_ms) ||
        return 1

    duration=$((finished - RUN_STARTED))

    if (( duration < 0 )); then
        duration=null
    fi

    for id in "${TASK_IDS[@]}"
    do
        results+=(
            "$RUN_DIR/tasks/$id/result.json"
        )
    done

    jq -s \
        --arg policy "$POLICY" \
        --argjson jobs "$MAX_JOBS" \
        --argjson peak "$PEAK_ACTIVE" \
        --argjson started "$RUN_STARTED" \
        --argjson finished "$finished" \
        --argjson duration "$duration" \
        --argjson signal "$CANCEL_SIGNAL" \
        '{
            schema_version: 1,
            policy: $policy,
            concurrency_limit: $jobs,
            peak_active_tasks: $peak,
            started_ms: $started,
            recorded_ms: $finished,
            duration_ms: $duration,
            cancellation_signal: $signal,
            summary: {
                total: length,
                succeeded: (
                    map(select(.state == "succeeded"))
                    | length
                ),
                failed: (
                    map(select(.state == "failed"))
                    | length
                ),
                timed_out: (
                    map(select(.state == "timed_out"))
                    | length
                ),
                cancelled: (
                    map(select(.state == "cancelled"))
                    | length
                ),
                skipped: (
                    map(select(.state == "skipped"))
                    | length
                ),
                execution_errors: (
                    map(select(.state == "execution_error"))
                    | length
                )
            },
            tasks: .
        }' "${results[@]}" \
        > "$RUN_DIR/.report.tmp" ||
        return 1

    mv -T -- \
        "$RUN_DIR/.report.tmp" \
        "$RUN_DIR/report.json"
}
