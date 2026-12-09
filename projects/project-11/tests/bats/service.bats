#!/usr/bin/env bats

setup() {
    PROJECT=$(
        cd -P -- "$BATS_TEST_DIRNAME/../.." &&
        pwd -P
    )

    MOCK_BIN="$BATS_TEST_TMPDIR/mock-bin"

    mkdir -p -- "$MOCK_BIN"

    export PATH="$MOCK_BIN:$PATH"
}

@test "active service is classified as healthy" {
    cat > "$MOCK_BIN/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'active\n'
exit 0
EOF

    chmod u+x "$MOCK_BIN/systemctl"

    run "$PROJECT/subjects/service-probe.sh" example.service

    [ "$status" -eq 0 ]
    [ "$output" = "HEALTHY" ]
}

@test "inactive service is classified as unhealthy" {
    cat > "$MOCK_BIN/systemctl" <<'EOF'
#!/usr/bin/env bash
printf 'inactive\n'
exit 3
EOF

    chmod u+x "$MOCK_BIN/systemctl"

    run "$PROJECT/subjects/service-probe.sh" example.service

    [ "$status" -eq 1 ]
    [ "$output" = "UNHEALTHY" ]
}
