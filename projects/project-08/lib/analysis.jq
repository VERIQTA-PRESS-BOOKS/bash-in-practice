def is_error:
    .level == "ERROR" or .level == "FATAL";

def completed_requests:
    map(
        select(
            .service == "api-gateway" and
            .event == "request_completed" and
            .status != null
        )
    );

def failed_requests:
    map(
        select(.status >= 500 and .status <= 599)
    );

def frequency($field):
    group_by(.[$field]) |

    map({
        name: .[0][$field],
        count: length
    }) |

    sort_by(-.count, .name);

def percentile($fraction):
    sort |

    if length == 0 then
        null
    else
        .[((length * $fraction | ceil) - 1)]
    end;

def median:
    sort |

    length as $n |

    if $n == 0 then
        null

    elif ($n % 2) == 1 then
        .[($n / 2 | floor)]

    else
        (
            .[($n / 2) - 1] +
            .[$n / 2]
        ) / 2

    end;

def latency_metrics:
    completed_requests |

    map(
        select(.duration_ms != null) |
        .duration_ms
    ) as $values |

    {
        samples: ($values | length),

        minimum_ms: (
            if ($values | length) == 0
            then null
            else ($values | min)
            end
        ),

        maximum_ms: (
            if ($values | length) == 0
            then null
            else ($values | max)
            end
        ),

        mean_ms: (
            if ($values | length) == 0
            then null
            else (
                ($values | add) /
                ($values | length)
            )
            end
        ),

        median_ms: ($values | median),

        p95_ms: ($values | percentile(0.95)),

        p99_ms: ($values | percentile(0.99))
    };

def request_metrics:
    completed_requests as $requests |

    ($requests | length) as $total |

    ($requests | failed_requests | length) as $failed |

    {
        completed: $total,
        failed: $failed,

        failure_rate_percent: (
            if $total == 0
            then null
            else ($failed / $total * 100)
            end
        )
    };

def summary:
    {
        total_events: length,

        error_events: (
            map(select(is_error)) | length
        ),

        first_timestamp: (
            if length == 0
            then null
            else (min_by(.epoch) | .timestamp)
            end
        ),

        last_timestamp: (
            if length == 0
            then null
            else (max_by(.epoch) | .timestamp)
            end
        ),

        by_level: frequency("level"),

        by_service: frequency("service"),

        requests: request_metrics,

        latency: latency_metrics
    };

def error_report:
    map(select(is_error)) |

    {
        total_errors: length,
        by_service: frequency("service"),
        by_event: frequency("event")
    };

def trace($id):
    map(select(.request_id == $id)) |

    sort_by(.epoch, .source_file, .source_line) |

    {
        request_id: $id,

        event_count: length,

        services: (
            map(.service) | unique
        ),

        observed_span_seconds: (
            if length == 0 then
                null
            else
                (.[-1].epoch - .[0].epoch)
            end
        ),

        events: .
    };

def error_windows($seconds):
    map(
        select(is_error) |

        . + {
            window_epoch: (
                (.epoch / $seconds | floor) *
                $seconds
            )
        }
    ) |

    group_by(.window_epoch) |

    map({
        window_start: (
            .[0].window_epoch | todateiso8601
        ),

        window_end_exclusive: (
            (.[0].window_epoch + $seconds) |
            todateiso8601
        ),

        error_count: length,

        services: (
            map(.service) | unique
        )
    });

def detect($config):
    . as $records |

    request_metrics as $requests |

    latency_metrics as $latency |

    (
        map(
            select(
                .service == "authentication-service" and
                .event == "authentication_failed"
            )
        ) | length
    ) as $auth_failures |

    (
        [
            if (
                $requests.completed >=
                    $config.minimum_requests and

                $requests.failure_rate_percent >=
                    $config.failure_rate_percent
            ) then

                {
                    type: "high_failure_rate",
                    observed: $requests.failure_rate_percent,
                    threshold: $config.failure_rate_percent,
                    unit: "percent"
                }

            else empty
            end,

            if (
                $latency.samples >=
                    $config.minimum_requests and

                $latency.p95_ms >=
                    $config.p95_latency_ms
            ) then

                {
                    type: "high_p95_latency",
                    observed: $latency.p95_ms,
                    threshold: $config.p95_latency_ms,
                    unit: "milliseconds"
                }

            else empty
            end,

            if (
                $auth_failures >=
                    $config.authentication_failures
            ) then

                {
                    type: "authentication_failure_threshold",
                    observed: $auth_failures,
                    threshold: $config.authentication_failures,
                    unit: "events"
                }

            else empty
            end
        ]

        +

        (
            $records |
            error_windows($config.window_seconds) |

            map(
                select(
                    .error_count >=
                    $config.error_burst_count
                ) |

                {
                    type: "error_burst",
                    observed: .error_count,
                    threshold: $config.error_burst_count,
                    unit: "events",
                    window_start,
                    window_end_exclusive,
                    services
                }
            )
        )
    ) as $alerts |

    {
        method: "configured_thresholds",
        alert_count: ($alerts | length),
        alerts: $alerts
    };

if $mode == "summary" then

    summary

elif $mode == "errors" then

    error_report

elif $mode == "latency" then

    latency_metrics

elif $mode == "trace" then

    trace($request_id)

elif $mode == "detect" then

    detect($thresholds[0])

elif $mode == "report" then

    {
        schema_version: 1,
        analysis: summary,
        errors: error_report,
        detection: detect($thresholds[0])
    }

else

    error("Unsupported analysis mode")

end
