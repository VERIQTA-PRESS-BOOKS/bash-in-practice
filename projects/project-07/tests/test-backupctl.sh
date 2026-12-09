#!/usr/bin/env bash

umask 077

project=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
) || exit 1

workspace=$(mktemp -d "$project/tests/p07-test.XXXXXXXX") ||
    exit 1

passed=0
failed=0
number=0

run_test() {
    local description=$1
    local function_name=$2
    local lab

    number=$((number + 1))

    lab="$workspace/test-$number"

    mkdir -p "$lab" || exit 1

    cp -a \
        "$project/bin" \
        "$project/lib" \
        "$project/config" \
        "$project/source" \
        "$lab/" || exit 1

    mkdir -p \
        "$lab/repository" \
        "$lab/recovery" \
        "$lab/evidence" \
        "$lab/logs" || exit 1

    if (
        APP="$lab/bin/backupctl"
        LAB="$lab"

        "$function_name"
    ) > "$workspace/test-$number.stdout" \
      2> "$workspace/test-$number.stderr"; then

        printf 'PASS: %s\n' "$description"
        passed=$((passed + 1))
    else
        printf 'FAIL: %s\n' "$description"
        failed=$((failed + 1))
    fi
}

expect_status() {
    local expected=$1
    local actual

    shift

    "$@"
    actual=$?

    if (( actual != expected )); then
        printf 'Expected status %s; observed %s\n' \
            "$expected" "$actual" >&2

        return 1
    fi

    return 0
}

make_backup() {
    ID=$("$APP" create) || return 1

    [[ -d $LAB/repository/$ID ]]
}

test_help() {
    expect_status 0 "$APP" --help
}

test_missing_command() {
    expect_status 2 "$APP"
}

test_unknown_command() {
    expect_status 2 "$APP" nonexistent
}

test_empty_inventory() {
    local output

    output=$("$APP" list) || return 1

    [[ -z $output ]]
}

test_create() {
    make_backup
}

test_artifacts() {
    make_backup || return 1

    local artifact

    for artifact in \
        archive.tar.gz files.sha256 tree.list \
        metadata.json artifacts.sha256
    do
        [[ -f $LAB/repository/$ID/$artifact ]] ||
            return 1
    done
}

test_metadata() {
    make_backup || return 1

    jq -e \
        --arg id "$ID" \
        '
        .backup_id == $id and
        .file_count == 9 and
        .capture_validation == "passed"
        ' "$LAB/repository/$ID/metadata.json"
}

test_verify() {
    make_backup || return 1

    expect_status 0 "$APP" verify "$ID"
}

test_restore() {
    make_backup || return 1

    "$APP" restore "$ID" restored || return 1

    diff -r \
        "$LAB/source/inventory-service" \
        "$LAB/recovery/restored"
}

test_hidden_file() {
    make_backup || return 1

    "$APP" restore "$ID" restored || return 1

    cmp -s \
        "$LAB/source/inventory-service/.application-version" \
        "$LAB/recovery/restored/.application-version"
}

test_empty_directory() {
    make_backup || return 1

    "$APP" restore "$ID" restored || return 1

    [[ -d $LAB/recovery/restored/data/pending ]]
}

test_space_filename() {
    make_backup || return 1

    "$APP" restore "$ID" restored || return 1

    cmp -s \
        "$LAB/source/inventory-service/data/daily report.txt" \
        "$LAB/recovery/restored/data/daily report.txt"
}

test_corruption() {
    make_backup || return 1

    printf 'CORRUPTED\n' \
        >> "$LAB/repository/$ID/archive.tar.gz"

    expect_status 1 "$APP" verify "$ID"
}

test_missing_artifact() {
    make_backup || return 1

    rm -- "$LAB/repository/$ID/files.sha256" ||
        return 1

    expect_status 1 "$APP" verify "$ID"
}

test_modified_metadata() {
    make_backup || return 1

    printf '\n' >> "$LAB/repository/$ID/metadata.json"

    expect_status 1 "$APP" verify "$ID"
}

test_corrupt_restore_rejected() {
    make_backup || return 1

    printf 'CORRUPTED\n' \
        >> "$LAB/repository/$ID/archive.tar.gz"

    expect_status 1 "$APP" restore "$ID" restored ||
        return 1

    [[ ! -e $LAB/recovery/restored ]]
}

test_invalid_identifier() {
    expect_status 2 "$APP" verify '../../outside'
}

test_missing_backup() {
    expect_status 3 "$APP" verify \
        backup-20000101T000000Z-AAAAAAAA
}

test_invalid_destination() {
    make_backup || return 1

    expect_status 2 "$APP" restore "$ID" '../outside'
}

test_existing_destination() {
    make_backup || return 1

    mkdir "$LAB/recovery/existing" || return 1

    printf 'protected\n' \
        > "$LAB/recovery/existing/data.txt"

    expect_status 2 "$APP" restore "$ID" existing ||
        return 1

    grep -Fxq protected \
        "$LAB/recovery/existing/data.txt"
}

test_symlink_source() {
    ln -s /etc/hostname \
        "$LAB/source/inventory-service/test-link" ||
        return 1

    expect_status 2 "$APP" create
}

test_missing_source() {
    mv \
        "$LAB/source/inventory-service" \
        "$LAB/source/unavailable" ||
        return 1

    expect_status 3 "$APP" create
}

test_drill() {
    local report

    make_backup || return 1

    report=$("$APP" drill "$ID") || return 1

    jq -e '
        .recovery_validation == "passed" and
        .exit_status == 0
    ' "$report"
}

test_failed_drill() {
    local report
    local status

    make_backup || return 1

    printf 'CORRUPTED\n' \
        >> "$LAB/repository/$ID/archive.tar.gz"

    report=$("$APP" drill "$ID")
    status=$?

    (( status == 1 )) || return 1

    jq -e '
        .recovery_validation == "failed" and
        .exit_status == 1
    ' "$report"
}

test_lock() {
    printf 'LOCK_TIMEOUT=0\n' \
        > "$LAB/config/backup.conf"

    (
        exec 8>> "$LAB/repository/.backupctl.lock" ||
            exit 1

        flock -x 8 || exit 1

        expect_status 5 "$APP" create
    )
}

test_staging_hidden() {
    local output

    mkdir "$LAB/repository/.staging-incomplete" ||
        return 1

    output=$("$APP" list) || return 1

    [[ -z $output ]]
}

test_invalid_config() {
    printf 'RETENTION_DAYS=-1\n' \
        > "$LAB/config/backup.conf"

    expect_status 2 "$APP" create
}

test_prune_preview() {
    make_backup || return 1

    "$APP" prune || return 1

    [[ -d $LAB/repository/$ID ]]
}

test_minimum_protection() {
    make_backup || return 1

    "$APP" prune --apply || return 1

    [[ -d $LAB/repository/$ID ]]
}

test_unique_identifiers() {
    local first
    local second

    first=$("$APP" create) || return 1
    second=$("$APP" create) || return 1

    [[ $first != "$second" ]]
}

test_retention_expired() {
    local old_epoch
    local old_timestamp
    local old_id
    local directory

    make_backup || return 1

    old_epoch=$(date -u -d '10 days ago' +%s) ||
        return 1

    old_timestamp=$(
        date -u -d "@$old_epoch" '+%Y%m%dT%H%M%SZ'
    ) || return 1

    old_id="backup-$old_timestamp-TEST0001"

    directory="$LAB/repository/$old_id"

    cp -a "$LAB/repository/$ID" "$directory" ||
        return 1

    jq \
        --arg id "$old_id" \
        --argjson epoch "$old_epoch" \
        '.backup_id = $id | .created_epoch = $epoch' \
        "$directory/metadata.json" \
        > "$directory/metadata.tmp" ||
        return 1

    mv "$directory/metadata.tmp" \
        "$directory/metadata.json" ||
        return 1

    (
        cd "$directory" || exit 1

        sha256sum \
            archive.tar.gz files.sha256 \
            tree.list metadata.json \
            > artifacts.sha256
    ) || return 1

    cat > "$LAB/config/backup.conf" <<'EOF'
RETENTION_DAYS=7
MIN_BACKUPS=1
LOCK_TIMEOUT=5
EOF

    "$APP" prune || return 1

    [[ -d $directory ]] || return 1

    "$APP" prune --apply || return 1

    [[ ! -e $directory &&
       -d $LAB/repository/$ID ]]
}

printf 'BACKUPCTL INTEGRATION VALIDATION\n\n'

run_test "Application help" test_help
run_test "Missing command" test_missing_command
run_test "Unknown command" test_unknown_command
run_test "Empty inventory" test_empty_inventory
run_test "Backup creation" test_create
run_test "Required artifacts" test_artifacts
run_test "Backup metadata" test_metadata
run_test "Backup verification" test_verify
run_test "Verified restoration" test_restore
run_test "Hidden-file recovery" test_hidden_file
run_test "Empty-directory recovery" test_empty_directory
run_test "Filename containing spaces" test_space_filename
run_test "Archive corruption detection" test_corruption
run_test "Missing artifact detection" test_missing_artifact
run_test "Metadata modification detection" test_modified_metadata
run_test "Corrupted recovery rejected" test_corrupt_restore_rejected
run_test "Invalid identifier rejection" test_invalid_identifier
run_test "Unavailable backup" test_missing_backup
run_test "Invalid recovery destination" test_invalid_destination
run_test "Recovery overwrite protection" test_existing_destination
run_test "Unsupported symbolic link" test_symlink_source
run_test "Unavailable source" test_missing_source
run_test "Successful recovery drill" test_drill
run_test "Failed recovery evidence" test_failed_drill
run_test "Repository locking" test_lock
run_test "Incomplete backup hidden" test_staging_hidden
run_test "Invalid configuration" test_invalid_config
run_test "Retention preview" test_prune_preview
run_test "Minimum backup protection" test_minimum_protection
run_test "Unique backup identifiers" test_unique_identifiers
run_test "Expired backup removal" test_retention_expired

printf '\nPassed: %s\n' "$passed"
printf 'Failed: %s\n' "$failed"
printf 'Evidence directory: %s\n' "$workspace"

if (( failed > 0 )); then
    printf 'VALIDATION FAILED\n'
    exit 1
fi

printf 'VALIDATION PASSED\n'
exit 0
