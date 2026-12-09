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

def valid_resource:
    type == "object" and
    (keys | sort) == ["mode", "path", "sha256"] and
    (.path | valid_path) and
    (
        .sha256 |
        type == "string" and
        test("^[a-f0-9]{64}$")
    ) and
    (
        .mode |
        type == "string" and
        test("^[0-7]{4}$")
    );

type == "object" and
(keys | sort) ==
[
    "created_at",
    "policy_id",
    "resources",
    "schema_version"
] and
.schema_version == 1 and
(.policy_id | valid_id) and
(
    .created_at |
    type == "string" and
    test(
        "^[0-9]{4}-[0-9]{2}-[0-9]{2}T" +
        "[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"
    )
) and
(
    .resources |
    type == "array" and
    length >= 1 and
    length <= 1000 and
    all(.[]; valid_resource) and
    ((map(.path) | unique | length) == length)
)
