#!/usr/bin/env bash

set -o pipefail
umask 077

PROJECT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

APP="$PROJECT/bin/healthctl"
POLICY="$PROJECT/config/default.json"

WORK=$(mktemp -d) || exit 1

trap 'rm -rf -- "$WORK"' EXIT

passed=0
failed=0

run_case() {
    local name=$1
    local expected_status=$2
    local expression=$3

    shift 3

    local output="$WORK/$name.json"
    local errors="$WORK/$name.stderr"
    local observed

    "$APP" assess \
        --format json \
        "$@" \
        > "$output" \
        2> "$errors"

    observed=$?

    if (( observed != expected_status )); then
        printf 'FAIL: %s — expected %s, observed %s\n' \
            "$name" "$expected_status" "$observed"

        cat "$errors" >&2

        failed=$((failed + 1))
        return
    fi

    if [[ -n $expression ]] &&
       ! jq -e "$expression" "$output" >/dev/null
    then
        printf 'FAIL: %s — report assertion failed\n' \
            "$name"

        cat "$output"

        failed=$((failed + 1))
        return
    fi

    printf 'PASS: %s\n' "$name"
    passed=$((passed + 1))
}

run_case healthy 0 '
    .overall == "OK" and
    .complete == true and
    .summary.total == 11 and
    .summary.ok == 11
' --fixture "$PROJECT/fixtures/healthy"

run_case warning 1 '
    .overall == "WARNING" and
    .complete == true and
    .summary.warning == 11
' --fixture "$PROJECT/fixtures/warning"

run_case critical 2 '
    .overall == "CRITICAL" and
    .complete == true and
    .summary.critical == 11
' --fixture "$PROJECT/fixtures/critical"

run_case incomplete 3 '
    .overall == "UNKNOWN" and
    .complete == false and
    .summary.unknown == 3
' --fixture "$PROJECT/fixtures/incomplete"

run_case cpu_calculation 0 '
    any(.results[];
        .id == "cpu" and .value == 30)
' --fixture "$PROJECT/fixtures/healthy"

run_case normalized_load 1 '
    any(.results[];
        .id == "load" and .value == 1.5)
' --fixture "$PROJECT/fixtures/warning"

run_case memory_calculation 2 '
    any(.results[];
        .id == "memory" and .value == 98)
' --fixture "$PROJECT/fixtures/critical"

run_case swap_calculation 2 '
    any(.results[];
        .id == "swap" and .value == 95)
' --fixture "$PROJECT/fixtures/critical"

run_case inode_exhaustion 2 '
    any(.results[];
        .id == "inodes" and
        .value == 100 and
        .state == "CRITICAL")
' --fixture "$PROJECT/fixtures/critical"

run_case service_failure 2 '
    any(.results[];
        .id == "service" and
        .state == "CRITICAL")
' --fixture "$PROJECT/fixtures/critical"

run_case zombie_count 2 '
    any(.results[];
        .id == "zombies" and .value == 12)
' --fixture "$PROJECT/fixtures/critical"

run_case blocked_count 2 '
    any(.results[];
        .id == "blocked" and .value == 15)
' --fixture "$PROJECT/fixtures/critical"

run_case pressure_calculation 2 '
    any(.results[];
        .id == "io_pressure" and .value == 40)
' --fixture "$PROJECT/fixtures/critical"

run_case summary_consistency 2 '
    .summary.total == (
        .summary.ok +
        .summary.warning +
        .summary.critical +
        .summary.unknown +
        .summary.skipped
    ) and
    (.results | length) == .summary.total
' --fixture "$PROJECT/fixtures/critical"

jq '
    .thresholds.cpu.warning = 95 |
    .thresholds.cpu.critical = 75
' "$POLICY" > "$WORK/invalid-policy.json" ||
    exit 1

run_case invalid_policy 4 "" \
    --config "$WORK/invalid-policy.json" \
    --fixture "$PROJECT/fixtures/healthy"

run_case missing_fixture 3 "" \
    --fixture "$WORK/nonexistent"

run_case missing_config 3 "" \
    --config "$WORK/nonexistent.json"

run_case duplicate_option 4 "" \
    --fixture "$PROJECT/fixtures/healthy" \
    --fixture "$PROJECT/fixtures/healthy"

jq '.pressure_enabled = false' \
    "$POLICY" > "$WORK/no-pressure.json" ||
    exit 1

run_case disabled_pressure 0 '
    .summary.skipped == 2 and
    .complete == true
' --config "$WORK/no-pressure.json" \
   --fixture "$PROJECT/fixtures/healthy"

cp -a \
    "$PROJECT/fixtures/healthy" \
    "$WORK/no-swap" ||
    exit 1

sed -i \
    -e 's/^SwapTotal:.*/SwapTotal: 0 kB/' \
    -e 's/^SwapFree:.*/SwapFree: 0 kB/' \
    "$WORK/no-swap/meminfo" ||
    exit 1

run_case no_swap 0 '
    any(.results[];
        .id == "swap" and
        .state == "SKIPPED")
' --fixture "$WORK/no-swap"

cp -a \
    "$PROJECT/fixtures/critical" \
    "$WORK/mixed" ||
    exit 1

rm -- "$WORK/mixed/cpu-second" ||
    exit 1

run_case mixed_severity 2 '
    .overall == "CRITICAL" and
    .complete == false and
    .summary.critical == 10 and
    .summary.unknown == 1
' --fixture "$WORK/mixed"

cp -a \
    "$PROJECT/fixtures/healthy" \
    "$WORK/boundary" ||
    exit 1

cat > "$WORK/boundary/filesystems.json" <<'EOF'
{
  "/": {
    "blocks": 75,
    "inodes": 90
  }
}
EOF

run_case inclusive_boundaries 2 '
    any(.results[];
        .id == "disk" and
        .state == "WARNING") and
    any(.results[];
        .id == "inodes" and
        .state == "CRITICAL")
' --fixture "$WORK/boundary"

cp -a \
    "$PROJECT/fixtures/healthy" \
    "$WORK/invalid-memory" ||
    exit 1

sed -i '/^MemAvailable:/d' \
    "$WORK/invalid-memory/meminfo" ||
    exit 1

run_case invalid_memory 3 '
    any(.results[];
        .id == "memory" and
        .state == "UNKNOWN") and
    any(.results[];
        .id == "swap" and
        .state == "OK")
' --fixture "$WORK/invalid-memory"

cp -a \
    "$PROJECT/fixtures/healthy" \
    "$WORK/invalid-cpu" ||
    exit 1

printf 'cpu 100 0 50 800 50 0 0 0 0 0\n' \
    > "$WORK/invalid-cpu/cpu-second"

run_case invalid_cpu_counters 3 '
    any(.results[];
        .id == "cpu" and
        .state == "UNKNOWN" and
        .value == null)
' --fixture "$WORK/invalid-cpu"

printf '\nHEALTHCTL REGRESSION VALIDATION\n'
printf 'Passed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"

(( failed == 0 ))
