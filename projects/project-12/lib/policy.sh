#!/usr/bin/env bash

validate_policy() {
    local file=$1

    [[ -f $file && -r $file ]] ||
        return 1

    jq -es '
        def bounded_integer($min; $max):
            type == "number" and
            . == floor and
            . >= $min and
            . <= $max;

        def threshold($max):
            type == "object" and
            (keys | sort) == ["critical", "warning"] and
            (.warning | type == "number") and
            (.critical | type == "number") and
            .warning >= 0 and
            .critical <= $max and
            .warning < .critical;

        length == 1 and
        (
            .[0] |

            type == "object" and

            (keys | sort) == [
                "command_timeout_seconds",
                "cpu_sample_seconds",
                "filesystems",
                "pressure_enabled",
                "schema_version",
                "services",
                "thresholds"
            ] and

            .schema_version == 1 and

            (.cpu_sample_seconds |
                bounded_integer(1; 10)) and

            (.command_timeout_seconds |
                bounded_integer(1; 30)) and

            (.pressure_enabled |
                type == "boolean") and

            (.filesystems |
                type == "array" and
                length > 0 and
                length <= 64 and
                all(.[];
                    type == "string" and
                    startswith("/") and
                    (test("[[:cntrl:]]") | not)
                ) and
                length == (unique | length)
            ) and

            (.services |
                type == "array" and
                length <= 64 and
                all(.[];
                    type == "string" and
                    test("^[A-Za-z0-9][A-Za-z0-9_.@-]*[.]service$")
                ) and
                length == (unique | length)
            ) and

            (.thresholds |
                type == "object" and
                (keys | sort) == [
                    "blocked",
                    "cpu",
                    "disk",
                    "inodes",
                    "io_pressure",
                    "load",
                    "memory",
                    "memory_pressure",
                    "swap",
                    "zombies"
                ] and

                (.cpu | threshold(100)) and
                (.load | threshold(1000)) and
                (.memory | threshold(100)) and
                (.swap | threshold(100)) and
                (.disk | threshold(100)) and
                (.inodes | threshold(100)) and
                (.zombies | threshold(1000000)) and
                (.blocked | threshold(1000000)) and
                (.memory_pressure | threshold(100)) and
                (.io_pressure | threshold(100))
            )
        )
    ' "$file" >/dev/null
}
