#!/usr/bin/env bash
# Run the companion checks in a private copy so generated evidence stays separate.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: bash scripts/verify-labs.sh [all | chapter NUMBER | project NUMBER | capstone]

Run a copy of the selected lab on Ubuntu. With no arguments, check every lab.
Chapter 18 and Project 14 need loopback port 8080.
Project 15 needs loopback port 18090.
EOF
}

mode=${1:-all}
number=
case "$mode" in
    -h|--help)
        usage
        exit 0
        ;;
    all|capstone)
        if (( $# > 1 )); then
            usage >&2
            exit 2
        fi
        ;;
    chapter|project)
        if [[ $# != 2 || ! $2 =~ ^[0-9]{1,2}$ ]]; then
            usage >&2
            exit 2
        fi
        maximum=20
        [[ $mode == project ]] && maximum=15
        if (( 10#$2 < 1 || 10#$2 > maximum )); then
            usage >&2
            exit 2
        fi
        printf -v number '%02d' "$((10#$2))"
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

selected() {
    [[ "$mode" == all || ( "$mode" == "$1" && "$number" == "${2:-}" ) ]]
}

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
lab=$(mktemp -d)
fixture_pid=
cleanup() {
    if [[ -n "$fixture_pid" ]]; then
        kill "$fixture_pid" 2>/dev/null || true
        wait "$fixture_pid" 2>/dev/null || true
    fi
    # Project 15 leaves completed release directories read-only.
    chmod -R u+rwX "$lab"
    rm -rf -- "$lab"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -p "$lab/temp" "$lab/source"
if git -C "$repo" rev-parse --show-toplevel 2>/dev/null | grep -Fxq -- "$repo"; then
    git -C "$repo" ls-files -z --cached --others --exclude-standard -- chapters projects capstone |
        tar -C "$repo" --null -cf - -T - |
        tar -C "$lab/source" -xf -
else
    tar -C "$repo" --exclude='._*' -cf - chapters projects capstone |
        tar -C "$lab/source" -xf -
fi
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

if [[ "$mode" == all ]]; then
    while IFS= read -r -d '' script; do
        if grep -Iq '^#!.*bash' "$script"; then
            bash -n "$script"
        fi
    done < <(find "$lab/source" -type f \( -name '*.sh' -o -path '*/bin/*' \) -print0)
fi

for dir in "$lab/source"/chapters/chapter-*; do
    chapter=${dir##*/}
    [[ "$chapter" == chapter-18 ]] && continue
    selected chapter "${chapter#chapter-}" || continue
    cd "$dir"
    check "$chapter" bash lab.sh
done

if selected project 01; then
    cd "$lab/source/projects/project-01"
    check 'Project 01' bash -c './collect-system-info.sh | grep -Fx "END OF REPORT"'
fi
if selected project 02; then
    cd "$lab/source/projects/project-02"
    check 'Project 02' bash -c './generate-config.sh < fixtures/development-input.txt && cmp config/application.conf tests/expected-development.conf'
fi

for task in '03 test-monitor' '04 test-batch' '05 test-logger' '06 test-opsctl' '07 test-backupctl' '08 test-logctl' '09 test-taskctl' '10 test-configctl' '11 verify-framework' '12 test-healthctl' '13 test-auditctl'; do
    read -r project_number test_name <<< "$task"
    selected project "$project_number" || continue
    cd "$lab/source/projects/project-$project_number"
    case "$project_number" in
        07) ./fixtures/prepare-source.sh ;;
        08) ./fixtures/generate-fixtures.sh ;;
        12|13) ./fixtures/create-fixtures.sh ;;
    esac
    check "Project $project_number" "tests/$test_name.sh"
    if [[ "$project_number" == 11 ]] && command -v bats >/dev/null; then
        check 'Project 11 Bats suite' bats tests/bats
    fi
done

if selected chapter 18 || selected project 14; then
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
    if selected chapter 18; then
        check 'chapter-18' bash "$lab/source/chapters/chapter-18/lab.sh"
    fi
    if selected project 14; then
        check 'Project 14' timeout 150s ./tests/test-apimon.sh
    fi
    kill "$fixture_pid"
    wait "$fixture_pid" 2>/dev/null || true
    fixture_pid=
fi

if selected project 15; then
    cd "$lab/source/projects/project-15"
    ./fixtures/create-releases.sh
    check 'Project 15' timeout 120s ./tests/test-deployctl.sh
fi

if selected capstone; then
    cd "$lab/source/capstone"
    printf 'DISK_THRESHOLD=100\nMEMORY_THRESHOLD=100\n' > config/verification.conf
    check 'Chapter 20 capstone' ./bin/server-ops --config config/verification.conf

    if command -v bats >/dev/null; then
        check 'Capstone Bats suite' bats tests/server-ops.bats
    fi
fi
