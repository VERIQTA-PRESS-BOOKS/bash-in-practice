def valid_id:
    type == "string" and
    test("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$");

def valid_path:
    type == "string" and
    length <= 512 and
    test("^[A-Za-z0-9._/-]+$") and
    (
        split("/") |
        all(.[]; . != "" and . != "." and . != "..")
    );

def valid_key:
    type == "array" and
    length >= 1 and
    length <= 32 and
    all(
        .[];
        type == "string" and
        test("^[A-Za-z0-9_-]{1,128}$")
    );

def valid_severity:
    . == "low" or
    . == "medium" or
    . == "high" or
    . == "critical";

def common_fields:
    (.id | valid_id) and
    (.path | valid_path) and
    (.severity | valid_severity);

def valid_rule:
    type == "object" and
    common_fields and
    (
        if .type == "file_exists" then
            (keys | sort) ==
            ["id", "path", "severity", "type"]

        elif .type == "file_mode" then
            (keys | sort) ==
            ["expected", "id", "path", "severity", "type"]
            and
            (
                .expected |
                type == "string" and
                test("^[0-7]{4}$")
            )

        elif .type == "json_equals" then
            (keys | sort) ==
            [
                "expected", "id", "key",
                "path", "severity", "type"
            ]
            and
            (.key | valid_key)

        elif .type == "json_range" then
            (keys | sort) ==
            [
                "id", "key", "maximum", "minimum",
                "path", "severity", "type"
            ]
            and
            (.key | valid_key)
            and
            (.minimum | type == "number")
            and
            (.maximum | type == "number")
            and
            (.minimum <= .maximum)

        else
            false
        end
    );

type == "object" and
(keys | sort) == ["policy_id", "rules", "schema_version"] and
.schema_version == 1 and
(.policy_id | valid_id) and
(
    .rules |
    type == "array" and
    length >= 1 and
    length <= 1000 and
    all(.[]; valid_rule) and
    ((map(.id) | unique | length) == length)
)
