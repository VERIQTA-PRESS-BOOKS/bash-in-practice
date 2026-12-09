def valid_text:
    type == "string" and
    length >= 1 and
    length <= 512 and
    test("\\S");

def valid_exception:
    type == "object" and
    (keys | sort) ==
    [
        "approval_reference",
        "expires_at",
        "owner",
        "reason",
        "rule_id"
    ] and
    (
        .rule_id |
        type == "string" and
        test("^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$")
    ) and
    (.owner | valid_text) and
    (.reason | valid_text) and
    (.approval_reference | valid_text) and
    (
        .expires_at |
        type == "string" and
        test(
            "^[0-9]{4}-[0-9]{2}-[0-9]{2}T" +
            "[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"
        )
    );

type == "object" and
(keys | sort) == ["exceptions", "schema_version"] and
.schema_version == 1 and
(
    .exceptions |
    type == "array" and
    length <= 1000 and
    all(.[]; valid_exception) and
    ((map(.rule_id) | unique | length) == length)
)
