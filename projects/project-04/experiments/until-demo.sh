#!/usr/bin/env bash

completed=0

until (( completed >= 3 ))
do
    completed=$((completed + 1))
    printf 'Completed operation: %s\n' "$completed"
done

printf 'Required operations completed\n'
