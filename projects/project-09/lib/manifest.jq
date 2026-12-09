def valid_id:
    type == "string" and
    test("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$");

def valid_argument:
    type == "string" and
    length <= 8192 and
    (contains("\u0000") | not);

def valid_timeout:
    type == "number" and
    . == floor and
    . >= 1 and
    . <= 3600;

def valid_task:
    type == "object" and
    (keys | sort) ==
        ["command", "id", "timeout_seconds"] and
    (.id | valid_id) and
    (
        .command |
        type == "array" and
        length >= 1 and
        length <= 128 and
        all(.[]; valid_argument) and
        (.[0] | length > 0)
    ) and
    (.timeout_seconds | valid_timeout);

type == "object" and
(keys | sort) == ["schema_version", "tasks"] and
.schema_version == 1 and
(
    .tasks |
    type == "array" and
    length >= 1 and
    length <= 1000 and
    all(.[]; valid_task) and
    (
        (map(.id) | unique | length) ==
        length
    )
)
