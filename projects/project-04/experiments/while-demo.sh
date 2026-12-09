#!/usr/bin/env bash

attempt=1

while (( attempt <= 3 ))
do
    printf 'Processing attempt: %s\n' "$attempt"
    attempt=$((attempt + 1))
done

printf 'Attempt limit reached\n'
