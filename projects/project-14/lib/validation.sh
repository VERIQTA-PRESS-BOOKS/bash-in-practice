#!/usr/bin/env bash

validate_configuration() {
    local config_file=$1

    if [[ ! -f "$config_file" ||
          ! -r "$config_file" ]]
    then
        error_message \
            "Configuration unavailable: $config_file"

        return "$EXIT_USAGE"
    fi

    if ! jq -e -s '

        def integer_between($min; $max):
            type == "number"
            and floor == .
            and . >= $min
            and . <= $max;

        def exact_keys($expected):
            type == "object"
            and keys == ($expected | sort);

        def endpoint_id:
            type == "string"
            and test(
                "\\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\\z"
            );

        def credential_name:
            . == null
            or (
                type == "string"
                and test(
                    "\\AAPIMON_[A-Z0-9_]{1,64}\\z"
                )
            );

        def safe_url($allow_http):
            type == "string"
            and length <= 2048
            and (
                test("[[:space:][:cntrl:]@#?]")
                | not
            )
            and (
                startswith("https://")
                or (
                    $allow_http
                    and test(
                        "\\Ahttp://127\\.0\\.0\\.1:[0-9]{1,5}/"
                    )
                )
            );

        length == 1
        and (
            .[0]
            | . as $config

            | exact_keys([
                "schema_version",
                "allow_loopback_http",
                "defaults",
                "endpoints"
            ])

            and .schema_version == 1

            and (
                .allow_loopback_http
                | type == "boolean"
            )

            and (
                .defaults

                | exact_keys([
                    "connect_timeout_seconds",
                    "request_timeout_seconds",
                    "warning_latency_ms",
                    "critical_latency_ms",
                    "max_attempts",
                    "retry_delay_seconds",
                    "max_retry_delay_seconds",
                    "max_body_bytes"
                ])

                and (
                    .connect_timeout_seconds
                    | integer_between(1; 30)
                )

                and (
                    .request_timeout_seconds
                    | integer_between(1; 120)
                )

                and (
                    .connect_timeout_seconds
                    <= .request_timeout_seconds
                )

                and (
                    .warning_latency_ms
                    | integer_between(1; 120000)
                )

                and (
                    .critical_latency_ms
                    | integer_between(1; 120000)
                )

                and (
                    .warning_latency_ms
                    < .critical_latency_ms
                )

                and (
                    .max_attempts
                    | integer_between(1; 5)
                )

                and (
                    .retry_delay_seconds
                    | integer_between(0; 30)
                )

                and (
                    .max_retry_delay_seconds
                    | integer_between(0; 60)
                )

                and (
                    .retry_delay_seconds
                    <= .max_retry_delay_seconds
                )

                and (
                    .max_body_bytes
                    | integer_between(1024; 1048576)
                )
            )

            and (
                .endpoints

                | type == "array"
                and length >= 1
                and length <= 100
            )

            and all(
                .endpoints[];

                exact_keys([
                    "id",
                    "url",
                    "expected_http_status",
                    "expected_health",
                    "auth_env"
                ])

                and (.id | endpoint_id)

                and (
                    .url
                    | safe_url(
                        $config.allow_loopback_http
                    )
                )

                and (
                    .expected_http_status
                    | integer_between(200; 299)
                )

                and (
                    .expected_health
                    | type == "string"
                    and length >= 1
                    and length <= 64
                )

                and (
                    .auth_env
                    | credential_name
                )
            )

            and (
                [.endpoints[].id]
                | length == (unique | length)
            )
        )

    ' "$config_file" >/dev/null
    then
        error_message \
            "Configuration failed schema validation"

        return "$EXIT_USAGE"
    fi

    return 0
}
