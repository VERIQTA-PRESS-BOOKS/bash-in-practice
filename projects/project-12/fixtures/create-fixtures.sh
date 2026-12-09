#!/usr/bin/env bash

set -e
set -o pipefail
umask 077

ROOT=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
)

for scenario in healthy warning critical incomplete
do
    target="$ROOT/$scenario"

    if [[ -e $target || -L $target ]]; then
        printf 'Fixture already exists: %s\n' \
            "$target" >&2

        exit 1
    fi
done

create_base() {
    local directory=$1

    mkdir -- "$directory"

    printf 'lab-server-01\n' > "$directory/hostname"
    printf '6.8.0-lab\n' > "$directory/kernel"
    printf '4\n' > "$directory/cpu-count"

    cat > "$directory/cpu-first" <<'EOF'
cpu 1000 0 500 8000 500 0 0 0 0 0
EOF

    cat > "$directory/cpu-second" <<'EOF'
cpu 1200 0 600 8700 500 0 0 0 0 0
EOF

    printf '0.80 0.70 0.60 2/120 1000\n' \
        > "$directory/loadavg"

    cat > "$directory/meminfo" <<'EOF'
MemTotal:       8000000 kB
MemFree:        1000000 kB
MemAvailable:   4000000 kB
SwapTotal:      2000000 kB
SwapFree:       1800000 kB
EOF

    cat > "$directory/filesystems.json" <<'EOF'
{
  "/": {
    "blocks": 40,
    "inodes": 20
  }
}
EOF

    cat > "$directory/services.json" <<'EOF'
{
  "systemd-journald.service": "active"
}
EOF

    cat > "$directory/processes" <<'EOF'
S
Ss
R+
I
Sl
EOF

    cat > "$directory/pressure-memory" <<'EOF'
some avg10=0.20 avg60=0.10 avg300=0.05 total=2000
full avg10=0.00 avg60=0.00 avg300=0.00 total=0
EOF

    cat > "$directory/pressure-io" <<'EOF'
some avg10=0.50 avg60=0.20 avg300=0.10 total=5000
full avg10=0.00 avg60=0.00 avg300=0.00 total=0
EOF
}

for scenario in healthy warning critical incomplete
do
    create_base "$ROOT/$scenario"
done

cat > "$ROOT/warning/cpu-second" <<'EOF'
cpu 1600 0 700 8200 500 0 0 0 0 0
EOF

printf '6.00 4.00 2.00 6/120 1000\n' \
    > "$ROOT/warning/loadavg"

cat > "$ROOT/warning/meminfo" <<'EOF'
MemTotal:       8000000 kB
MemFree:         200000 kB
MemAvailable:   1200000 kB
SwapTotal:      2000000 kB
SwapFree:        800000 kB
EOF

cat > "$ROOT/warning/filesystems.json" <<'EOF'
{
  "/": {
    "blocks": 82,
    "inodes": 80
  }
}
EOF

cat > "$ROOT/warning/services.json" <<'EOF'
{
  "systemd-journald.service": "activating"
}
EOF

printf 'S\nR\nZ\nD\nD\nD\n' \
    > "$ROOT/warning/processes"

printf 'some avg10=8.00 avg60=4.00 avg300=1.00 total=8000\n' \
    > "$ROOT/warning/pressure-memory"

printf 'some avg10=15.00 avg60=8.00 avg300=2.00 total=15000\n' \
    > "$ROOT/warning/pressure-io"

cat > "$ROOT/critical/cpu-second" <<'EOF'
cpu 1700 0 750 8050 500 0 0 0 0 0
EOF

printf '12.00 8.00 4.00 12/120 1000\n' \
    > "$ROOT/critical/loadavg"

cat > "$ROOT/critical/meminfo" <<'EOF'
MemTotal:       8000000 kB
MemFree:          50000 kB
MemAvailable:    160000 kB
SwapTotal:      2000000 kB
SwapFree:        100000 kB
EOF

cat > "$ROOT/critical/filesystems.json" <<'EOF'
{
  "/": {
    "blocks": 96,
    "inodes": 100
  }
}
EOF

cat > "$ROOT/critical/services.json" <<'EOF'
{
  "systemd-journald.service": "failed"
}
EOF

{
    printf 'S\nR\n'

    for ((i=0; i<12; i++))
    do
        printf 'Z\n'
    done

    for ((i=0; i<15; i++))
    do
        printf 'D\n'
    done
} > "$ROOT/critical/processes"

printf 'some avg10=25.00 avg60=18.00 avg300=8.00 total=25000\n' \
    > "$ROOT/critical/pressure-memory"

printf 'some avg10=40.00 avg60=25.00 avg300=12.00 total=40000\n' \
    > "$ROOT/critical/pressure-io"

rm -- \
    "$ROOT/incomplete/cpu-second" \
    "$ROOT/incomplete/pressure-io"

cat > "$ROOT/incomplete/services.json" <<'EOF'
{}
EOF

printf 'Created four independent health fixtures\n'
