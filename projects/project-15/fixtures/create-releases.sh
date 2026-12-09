#!/usr/bin/env bash

set -euo pipefail

ROOT=$(
    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." &&
    pwd -P
)

"$ROOT/bin/build-release" 2.0.0 healthy
"$ROOT/bin/build-release" 2.1.0 healthy
"$ROOT/bin/build-release" 2.2.0 not_ready
"$ROOT/bin/build-release" 2.3.0 wrong_version
"$ROOT/bin/build-release" 2.4.0 functional_failure
"$ROOT/bin/build-release" 2.5.0 startup_failure
