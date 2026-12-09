#!/usr/bin/env bash
set -euo pipefail

label=student
while getopts ':n:' flag; do
    case "$flag" in
        n) label=$OPTARG ;;
        :) printf 'Missing option value\n' >&2; exit 2 ;;
        *) printf 'Unknown option\n' >&2; exit 2 ;;
    esac
done
shift "$((OPTIND - 1))"
printf 'Name: %s\n' "$label"
printf 'Operands: %s\n' "$#"
