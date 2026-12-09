#!/usr/bin/env bash
set -euo pipefail

bash -n ../../capstone/bin/server-ops
bash ../../capstone/bin/server-ops --help
