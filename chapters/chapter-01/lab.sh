#!/usr/bin/env bash
set -euo pipefail

printf 'Interpreter: Bash %s\n' "$BASH_VERSION"
printf 'Directory: %s\n' "$PWD"
command -V printf
type -a bash
