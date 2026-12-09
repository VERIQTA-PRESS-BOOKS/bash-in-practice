def reject($line; $reason):
    {
        valid: false,
        source_file: $source,
        source_line: $line,
        reason: $reason
    };

def identifier:
    type == "string" and
    test("^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$");

def valid_status:
    . == null or
    (
        type == "number" and
        . == floor and
        . >= 100 and
        . <= 599
    );

def valid_duration:
    . == null or
    (
        type == "number" and
        . == floor and
        . >= 0 and
        . <= 86400000
    );

def valid_schema:
    type == "object" and

    (
        [
            "timestamp",
            "level",
            "service",
            "event",
            "request_id",
            "status",
            "duration_ms",
            "message"
        ] - keys | length == 0
    ) and

    (.timestamp | type == "string") and

    (
        .level |
        IN("DEBUG", "INFO", "WARN", "ERROR", "FATAL")
    ) and

    (.service | identifier) and
    (.event | identifier) and

    (
        .request_id |
        . == "" or identifier
    ) and

    (.status | valid_status) and
    (.duration_ms | valid_duration) and

    (
        .message |
        type == "string" and length <= 8192
    );

def normalized_epoch:
    . as $timestamp |

    if (
        test(
            "^[0-9]{4}-[0-9]{2}-[0-9]{2}T" +
            "[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"
        )
    ) then

        try (
            fromdateiso8601 as $epoch |

            if ($epoch | todateiso8601) == $timestamp
            then $epoch
            else null
            end
        ) catch null

    else
        null
    end;

foreach inputs as $raw (
    0;

    . + 1;

    . as $line |

    (
        try {
            parsed: true,
            record: ($raw | fromjson)
        }
        catch {
            parsed: false
        }
    ) as $decoded |

    if ($decoded.parsed | not) then

        reject($line; "invalid_json")

    elif ($decoded.record | valid_schema | not) then

        reject($line; "invalid_schema")

    else

        $decoded.record as $record |

        ($record.timestamp | normalized_epoch) as $epoch |

        if $epoch == null then

            reject($line; "invalid_timestamp")

        else

            {
                valid: true,
                record: {
                    timestamp: $record.timestamp,
                    epoch: $epoch,
                    level: $record.level,
                    service: $record.service,
                    event: $record.event,
                    request_id: $record.request_id,
                    status: $record.status,
                    duration_ms: $record.duration_ms,
                    message: $record.message,
                    source_file: $source,
                    source_line: $line
                }
            }

        end
    end
)
