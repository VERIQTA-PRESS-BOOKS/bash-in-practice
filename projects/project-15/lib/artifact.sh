#!/usr/bin/env bash

inspect_archive() {

    local archive=$1
    local listing
    local verbose_listing
    local expected

    expected=$'app.json\nmanifest.json\nserver.py'

    listing=$(
        LC_ALL=C timeout 10 \
            tar --quoting-style=escape \
                -tzf "$archive" |
            LC_ALL=C sort
    ) || return 1

    if [[ $listing != "$expected" ]]; then
        error "Unexpected archive members"
        return 1
    fi

    verbose_listing=$(
        LC_ALL=C timeout 10 \
            tar --quoting-style=escape \
                -tvzf "$archive"
    ) || return 1

    if ! printf '%s\n' "$verbose_listing" |
        awk -v maximum="$MAX_FILE_BYTES" '
            substr($1, 1, 1) != "-" {
                invalid = 1
            }

            $3 !~ /^[0-9]+$/ || $3 > maximum {
                invalid = 1
            }

            END {
                exit (invalid || NR != 3)
            }
        '
    then
        error "Unsupported archive member type or size"
        return 1
    fi
}

validate_release_files() {

    local stage=$1
    local manifest="$stage/manifest.json"
    local filename
    local expected
    local actual

    if ! jq -es '
        length == 1
        and (
            .[0]
            | type == "object"
            and .schema_version == 1
            and (
                .version
                | type == "string"
                and test(
                    "^[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}$"
                )
            )
            and (
                .files
                | keys == ["app.json", "server.py"]
            )
            and (
                [.files[]]
                | all(
                    type == "string"
                    and test("^[a-f0-9]{64}$")
                )
            )
        )
    ' "$manifest" >/dev/null; then

        error "Invalid release manifest"
        return 1
    fi

    CANDIDATE_VERSION=$(
        jq -r '.version' "$manifest"
    ) || return 1

    valid_version "$CANDIDATE_VERSION" || return 1

    for filename in server.py app.json; do

        [[ -f "$stage/$filename" ]] || return 1
        [[ ! -L "$stage/$filename" ]] || return 1

        expected=$(
            jq -r --arg name "$filename" \
                '.files[$name]' "$manifest"
        ) || return 1

        actual=$(
            sha256sum < "$stage/$filename"
        ) || return 1

        actual=${actual%% *}

        if [[ $actual != "$expected" ]]; then
            error "File checksum mismatch: $filename"
            return 1
        fi
    done

    jq -es \
        --arg version "$CANDIDATE_VERSION" '
        length == 1
        and (
            .[0]
            | .version == $version
            and (
                .mode as $mode
                | [
                    "healthy",
                    "not_ready",
                    "wrong_version",
                    "functional_failure",
                    "startup_failure"
                ]
                | index($mode) != null
            )
        )
    ' "$stage/app.json" >/dev/null || return 1

    python3 -m py_compile "$stage/server.py" ||
        return 1

    rm -rf -- "$stage/__pycache__"
}

prepare_release() {

    local archive=$1
    local expected=$2
    local actual
    local size
    local snapshot

    if [[ ! -f $archive || ! -r $archive ]]; then
        error "Artifact unavailable"
        return "$EXIT_RESOURCE"
    fi

    if [[ ! $expected =~ ^[a-f0-9]{64}$ ]]; then
        error "Invalid SHA-256 digest"
        return "$EXIT_USAGE"
    fi

    size=$(stat -c '%s' -- "$archive") ||
        return "$EXIT_INTERNAL"

    if (( size > MAX_ARTIFACT_BYTES )); then
        error "Artifact exceeds permitted size"
        return "$EXIT_REJECTED"
    fi

    STAGING_DIR=$(
        mktemp -d "$RELEASES/.stage.XXXXXXXX"
    ) || return "$EXIT_INTERNAL"

    snapshot="$STAGING_DIR/artifact.tar.gz"

    cp -- "$archive" "$snapshot" ||
        return "$EXIT_INTERNAL"

    size=$(stat -c '%s' -- "$snapshot") ||
        return "$EXIT_INTERNAL"

    (( size <= MAX_ARTIFACT_BYTES )) ||
        return "$EXIT_REJECTED"

    actual=$(sha256sum < "$snapshot") ||
        return "$EXIT_INTERNAL"

    actual=${actual%% *}

    if [[ $actual != "$expected" ]]; then
        error "Artifact checksum mismatch"
        return "$EXIT_REJECTED"
    fi

    inspect_archive "$snapshot" ||
        return "$EXIT_REJECTED"

    mkdir -- "$STAGING_DIR/payload" ||
        return "$EXIT_INTERNAL"

    timeout 10 tar \
        --no-same-owner \
        --no-same-permissions \
        -xzf "$snapshot" \
        -C "$STAGING_DIR/payload" ||
        return "$EXIT_REJECTED"

    validate_release_files "$STAGING_DIR/payload" ||
        return "$EXIT_REJECTED"

    local destination="$RELEASES/$CANDIDATE_VERSION"

    if [[ -e $destination || -L $destination ]]; then
        error "Release version already exists"
        return "$EXIT_REJECTED"
    fi

    chmod 400 "$STAGING_DIR/payload/"* ||
        return "$EXIT_INTERNAL"

    # A cross-directory rename needs write access to the moved directory.
    mv -T -- "$STAGING_DIR/payload" "$destination" ||
        return "$EXIT_INTERNAL"

    if ! chmod 500 -- "$destination"; then
        rm -rf -- "$destination" ||
            error "Cannot remove unpublished release directory: $destination"
        return "$EXIT_INTERNAL"
    fi

    rm -rf -- "$STAGING_DIR" ||
        return "$EXIT_INTERNAL"

    STAGING_DIR=
}
