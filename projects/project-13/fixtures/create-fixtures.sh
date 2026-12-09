#!/usr/bin/env bash

set -e
set -o pipefail
umask 077

ROOT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
)

BASE="$ROOT/baseline"

if [[ -e $BASE || -L $BASE ]]; then
    printf 'Fixture already exists: %s\n' \
        "$BASE" >&2

    exit 1
fi

mkdir -- "$BASE"

for id in \
    app-01 \
    db-01 \
    unreachable-01 \
    slow-01 \
    malformed-01 \
    incomplete-01 \
    dependency-01
do
    mkdir -- "$BASE/$id"

    printf '0\n' > "$BASE/$id/status"

    : > "$BASE/$id/stderr.txt"
done

cat > "$BASE/app-01/response.json" <<'EOF'
{
  "schema_version": 1,
  "collected_at": "2026-12-08T09:00:00Z",
  "hostname": "app-01",
  "kernel": "6.8.0-lab",
  "architecture": "x86_64",
  "os": {
    "id": "ubuntu",
    "version": "24.04"
  },
  "logical_cpus": 4,
  "memory_mib": 8192,
  "uptime_seconds": 86400,
  "root_filesystem": {
    "size_bytes": 100000000000,
    "used_bytes": 40000000000,
    "available_bytes": 60000000000,
    "usage_percent": 40
  },
  "services": [
    {
      "name": "ssh.service",
      "load": "loaded",
      "active": "active",
      "sub": "running"
    }
  ]
}
EOF

jq '
    .hostname = "db-01" |
    .logical_cpus = 2 |
    .memory_mib = 768 |
    .root_filesystem.used_bytes = 92000000000 |
    .root_filesystem.available_bytes = 8000000000 |
    .root_filesystem.usage_percent = 92
' "$BASE/app-01/response.json" \
    > "$BASE/db-01/response.json"

printf '255\n' \
    > "$BASE/unreachable-01/status"

printf 'Synthetic SSH connection failure\n' \
    > "$BASE/unreachable-01/stderr.txt"

printf '124\n' \
    > "$BASE/slow-01/status"

printf 'Synthetic collection deadline exceeded\n' \
    > "$BASE/slow-01/stderr.txt"

printf 'This is not a JSON document\n' \
    > "$BASE/malformed-01/response.json"

jq '
    .hostname = "incomplete-01" |
    .memory_mib = null |
    .services = null
' "$BASE/app-01/response.json" \
    > "$BASE/incomplete-01/response.json"

printf '10\n' \
    > "$BASE/dependency-01/status"

printf 'Missing remote dependency: jq\n' \
    > "$BASE/dependency-01/stderr.txt"

jq -n '
    {
        schema_version: 1,
        servers: (
            [
                "app-01",
                "db-01",
                "unreachable-01",
                "slow-01",
                "malformed-01",
                "incomplete-01",
                "dependency-01"
            ] |
            to_entries |
            map({
                id: .value,
                host: (.value + ".invalid"),
                port: 22,
                user: "auditor",
                role: (
                    if .value == "db-01" then
                        "database"
                    else
                        "application"
                    end
                ),
                environment: "fixture"
            })
        )
    }
' > "$BASE/servers.json"

printf 'Created seven deterministic audit fixtures\n'
