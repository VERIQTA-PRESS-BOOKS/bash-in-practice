#!/usr/bin/env bash

mock_command() {
    local name=$1
    local destination

    if [[ ! $name =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]]; then
        printf 'Invalid mock command name\n' >&2
        return 99
    fi

    destination="$TEST_WORK/mock-bin/$name"

    if [[ -e $destination || -L $destination ]]; then
        printf 'Mock already exists: %s\n' "$name" >&2
        return 99
    fi

    cat > "$destination" ||
        return 99

    chmod u+x "$destination" ||
        return 99

    hash -r
}
