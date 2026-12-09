#!/usr/bin/env bash

validate_inventory() {
    local file=$1

    [[ -f $file && -r $file ]] ||
        return 1

    jq -es '
        def identifier:
            type == "string" and
            test("^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$");

        def valid_host:
            type == "string" and
            length <= 253 and
            test("^[A-Za-z0-9][A-Za-z0-9.-]*$");

        def valid_user:
            type == "string" and
            test("^[a-z_][a-z0-9_-]{0,31}$");

        length == 1 and
        (
            .[0] |

            type == "object" and
            (keys | sort) == [
                "schema_version",
                "servers"
            ] and

            .schema_version == 1 and

            (.servers |
                type == "array" and
                length > 0 and
                length <= 100 and

                all(.[];
                    type == "object" and

                    (keys | sort) == [
                        "environment",
                        "host",
                        "id",
                        "port",
                        "role",
                        "user"
                    ] and

                    (.id | identifier) and
                    (.host | valid_host) and
                    (.user | valid_user) and
                    (.role | identifier) and
                    (.environment | identifier) and

                    (.port |
                        type == "number" and
                        . == floor and
                        . >= 1 and
                        . <= 65535)
                ) and

                length == (map(.id) | unique | length)
            )
        )
    ' "$file" >/dev/null
}

validate_policy() {
    local file=$1

    [[ -f $file && -r $file ]] ||
        return 1

    jq -es '
        def integer_between($min; $max):
            type == "number" and
            . == floor and
            . >= $min and
            . <= $max;

        length == 1 and
        (
            .[0] |

            type == "object" and

            (keys | sort) == [
                "allowed_os_ids",
                "maximum_root_usage_percent",
                "minimum_logical_cpus",
                "minimum_memory_mib",
                "required_services",
                "schema_version"
            ] and

            .schema_version == 1 and

            (.allowed_os_ids |
                type == "array" and
                length > 0 and
                length <= 32 and

                all(.[];
                    type == "string" and
                    test("^[a-z0-9._-]+$")
                ) and

                length == (unique | length)
            ) and

            (.minimum_logical_cpus |
                integer_between(1; 65536)) and

            (.minimum_memory_mib |
                integer_between(1; 1073741824)) and

            (.maximum_root_usage_percent |
                integer_between(1; 100)) and

            (.required_services |
                type == "array" and
                length <= 64 and

                all(.[];
                    type == "string" and
                    test("^[A-Za-z0-9][A-Za-z0-9_.@-]*[.]service$")
                ) and

                length == (unique | length)
            )
        )
    ' "$file" >/dev/null
}

validate_response() {
    local file=$1

    jq -es '
        def nullable_string:
            . == null or
            (
                type == "string" and
                length > 0 and
                length <= 1024 and
                (test("[[:cntrl:]]") | not)
            );

        def nonnegative_integer:
            type == "number" and
            . >= 0 and
            . == floor and
            . <= 9007199254740991;

        def nullable_integer:
            . == null or nonnegative_integer;

        length == 1 and
        (
            .[0] |

            type == "object" and

            (keys | sort) == [
                "architecture",
                "collected_at",
                "hostname",
                "kernel",
                "logical_cpus",
                "memory_mib",
                "os",
                "root_filesystem",
                "schema_version",
                "services",
                "uptime_seconds"
            ] and

            .schema_version == 1 and

            (.collected_at |
                type == "string" and
                test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")
            ) and

            (.hostname | nullable_string) and
            (.kernel | nullable_string) and
            (.architecture | nullable_string) and

            (.logical_cpus |
                . == null or
                (nonnegative_integer and . > 0)
            ) and

            (.memory_mib | nullable_integer) and
            (.uptime_seconds | nullable_integer) and

            (.os |
                type == "object" and
                (keys | sort) == ["id", "version"] and
                (.id | nullable_string) and
                (.version | nullable_string)
            ) and

            (.root_filesystem |
                . == null or
                (
                    type == "object" and

                    (keys | sort) == [
                        "available_bytes",
                        "size_bytes",
                        "usage_percent",
                        "used_bytes"
                    ] and

                    (.size_bytes | nonnegative_integer) and
                    (.used_bytes | nonnegative_integer) and
                    (.available_bytes | nonnegative_integer) and
                    (.usage_percent | nonnegative_integer)
                )
            ) and

            (.services |
                . == null or
                (
                    type == "array" and
                    length <= 10000 and

                    all(.[];
                        type == "object" and

                        (keys | sort) == [
                            "active",
                            "load",
                            "name",
                            "sub"
                        ] and

                        (.name |
                            type == "string" and
                            length <= 256 and
                            endswith(".service") and
                            (test("[[:cntrl:]]") | not)
                        ) and

                        (.active | nullable_string) and
                        (.load | nullable_string) and
                        (.sub | nullable_string)
                    ) and

                    length == (
                        map(.name) | unique | length
                    )
                )
            )
        )
    ' "$file" >/dev/null
}
