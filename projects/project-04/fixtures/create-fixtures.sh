#!/usr/bin/env bash

target=${1:-incoming}

if ! mkdir -p -- "$target"; then
    printf 'Cannot create fixture directory\n' >&2
    exit 1
fi

cat > "$target/web-01.log" <<'REPORT'
REPORT_VERSION=1
HOST=web-01
SERVICE=nginx
STATUS=running
REPORT

cat > "$target/database-01.log" <<'REPORT'
REPORT_VERSION=1
HOST=database-01
SERVICE=postgresql
STATUS=running
REPORT

cat > "$target/api gateway.log" <<'REPORT'
REPORT_VERSION=1
HOST=api-01
SERVICE=gateway
STATUS=running
REPORT

cat > "$target/worker[01].log" <<'REPORT'
REPORT_VERSION=1
HOST=worker-01
SERVICE=worker
STATUS=degraded
REPORT

: > "$target/empty.log"

cat > "$target/invalid-header.log" <<'REPORT'
HOST=unknown
SERVICE=unknown
STATUS=unknown
REPORT

printf 'Operational notes\n' > "$target/notes.txt"

mkdir -p -- "$target/archive"

if [[ ! -e "$target/linked-report.log" &&
      ! -L "$target/linked-report.log" ]]; then
    ln -s web-01.log "$target/linked-report.log" || exit 1
fi

printf 'Fixture dataset created in: %s\n' "$target"
