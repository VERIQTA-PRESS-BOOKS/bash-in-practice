#!/usr/bin/env bash

count=0

for report in report-01.log report-02.log report-03.log
do
    count=$((count + 1))
    printf 'Processing file %s: %s\n' "$count" "$report"
done

printf 'Total processed: %s\n' "$count"
