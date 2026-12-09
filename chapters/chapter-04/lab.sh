#!/usr/bin/env bash
set -euo pipefail

printf 'Collecting sample values\n' >&2
printf '%s\n' gamma alpha gamma | sort | uniq -c
