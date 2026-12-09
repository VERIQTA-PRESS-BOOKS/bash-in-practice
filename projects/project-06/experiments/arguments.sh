#!/usr/bin/env bash

printf 'Script name: %s\n' "$0"
printf 'Argument count: %s\n' "$#"

position=1

for argument in "$@"
do
    printf 'Argument %s: %q\n' \
        "$position" "$argument"

    position=$((position + 1))
done
