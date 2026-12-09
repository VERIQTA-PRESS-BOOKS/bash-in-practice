#!/usr/bin/env bash

set -u
umask 077

if (( $# != 1 )); then
    printf 'Usage: %s NEW_LAB_DIRECTORY\n' "$0" >&2
    exit 2
fi

root=$1

if [[ -e $root || -L $root ]]; then
    printf 'Target already exists: %s\n' "$root" >&2
    exit 3
fi

mkdir -- "$root" || exit 3

mkdir -- \
    "$root/etc" \
    "$root/security" || exit 3

cat > "$root/etc/application.json" <<'EOF' || exit 3
{
  "environment": "production",
  "debug": false,
  "port": 8443,
  "tls_enabled": true,
  "request_timeout": 30,
  "log_level": "info"
}
EOF

cat > "$root/etc/service.conf" <<'EOF' || exit 3
SERVICE_NAME=northstar
RESTART_POLICY=on-failure
EOF

cat > "$root/security/credentials.conf" <<'EOF' || exit 3
CREDENTIAL_PROVIDER=local-laboratory
TOKEN_REFERENCE=DEMO-NOT-A-REAL-SECRET
EOF

chmod 0640 "$root/etc/application.json" || exit 3
chmod 0644 "$root/etc/service.conf" || exit 3
chmod 0600 "$root/security/credentials.conf" || exit 3

printf 'Laboratory created: %s\n' "$root"
