#!/usr/bin/env bash
set -euo pipefail

bash -n deploy.sh
bash deploy.sh --help
