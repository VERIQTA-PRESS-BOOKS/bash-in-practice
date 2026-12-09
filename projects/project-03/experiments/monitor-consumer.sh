#!/usr/bin/env bash

MONITOR_FIXTURE=fixtures/usage-warning.txt \
MONITOR_LOG=tests/consumer-monitor.log \
./disk-monitor.sh

result=$?

if (( result == 0 )); then

    printf 'ACTION: No intervention required\n'

elif (( result == 1 )); then

    printf 'ACTION: Investigate storage growth\n'

elif (( result == 2 )); then

    printf 'ACTION: Escalate storage capacity incident\n'

else

    printf 'ACTION: Investigate monitoring failure\n'

fi

exit "$result"
