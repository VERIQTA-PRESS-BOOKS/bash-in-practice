#!/usr/bin/env bash
# Run the companion checks in a private copy so generated evidence stays separate.
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
lab=$(mktemp -d)
fixture_pid=
cleanup() {
    if [[ -n "$fixture_pid" ]]; then
        kill "$fixture_pid" 2>/dev/null || true
        wait "$fixture_pid" 2>/dev/null || true
    fi
    # Project 15 leaves completed release directories read-only.
    chmod -R u+rwX -- "$lab"
    rm -rf -- "$lab"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$lab/temp" "$lab/source"
tar -C "$repo" --exclude=.git --exclude='._*' -cf - chapters projects capstone |
    tar -C "$lab/source" -xf -
export TMPDIR="$lab/temp"

check() {
    local label=$1
    shift
    printf 'Checking %s\n' "$label"
    if "$@" > "$lab/check.log" 2>&1; then
        printf 'PASS %s\n' "$label"
    else
        cat "$lab/check.log" >&2
        return 1
    fi
}

while IFS= read -r -d '' script; do
    if grep -Iq '^#!.*bash' "$script"; then
        bash -n "$script"
    fi
done < <(find "$lab/source" -type f \( -name '*.sh' -o -path '*/bin/*' \) -print0)

for dir in "$lab/source"/chapters/chapter-*; do
    chapter=${dir##*/}
    [[ "$chapter" == chapter-18 ]] && continue
    cd "$dir"
    check "$chapter" bash lab.sh
done

cd "$lab/source/projects/project-01"
check 'Project 01' bash -c './collect-system-info.sh | grep -Fx "END OF REPORT"'
cd "$lab/source/projects/project-02"
check 'Project 02' bash -c './generate-config.sh < fixtures/development-input.txt && cmp config/application.conf tests/expected-development.conf'

for task in '03 test-monitor' '04 test-batch' '05 test-logger' '06 test-opsctl' '07 test-backupctl' '08 test-logctl' '09 test-taskctl' '10 test-configctl' '11 verify-framework' '12 test-healthctl' '13 test-auditctl'; do
    read -r number test_name <<< "$task"
    cd "$lab/source/projects/project-$number"
    case "$number" in
        07) ./fixtures/prepare-source.sh ;;
        08) ./fixtures/generate-fixtures.sh ;;
        12|13) ./fixtures/create-fixtures.sh ;;
    esac
    check "Project $number" "tests/$test_name.sh"
done

cd "$lab/source/projects/project-14"
python3 fixtures/api-server.py > "$lab/http.log" 2>&1 &
fixture_pid=$!
ready=0
for _ in {1..40}; do
    kill -0 "$fixture_pid" 2>/dev/null || break
    if curl --disable -fsS --max-time 1 http://127.0.0.1:8080/healthy >/dev/null 2>&1; then
        ready=1
        break
    fi
    sleep .1
done
if (( ! ready )); then
    cat "$lab/http.log" >&2
    printf 'The lab fixture needs loopback port 8080.\n' >&2
    exit 1
fi
check 'chapter-18' bash "$lab/source/chapters/chapter-18/lab.sh"
check 'Project 14' timeout 150s ./tests/test-apimon.sh
kill "$fixture_pid"
wait "$fixture_pid" 2>/dev/null || true
fixture_pid=

cd "$lab/source/projects/project-15"
./fixtures/create-releases.sh
check 'Project 15' timeout 120s ./tests/test-deployctl.sh

cd "$lab/source/capstone"
printf 'DISK_THRESHOLD=100\nMEMORY_THRESHOLD=100\n' > config/verification.conf
check 'Chapter 20 capstone' ./bin/server-ops --config config/verification.conf

if command -v bats >/dev/null; then
    check 'Capstone Bats suite' bats tests/server-ops.bats
    check 'Project 11 Bats suite' bats ../projects/project-11/tests/bats
fi
