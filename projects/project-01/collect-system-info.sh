#!/usr/bin/env bash

# Collect basic information about the local Linux system.

printf '%s\n' 'LINUX SYSTEM INFORMATION REPORT'
printf '%s\n' '================================'

printf '\n[1] Report time\n'
date

printf '\n[2] System identity\n'

printf 'Hostname: '
hostname

printf 'Current user: '
id -un

printf '\n[3] Operating system\n'
cat /etc/os-release

printf '\n[4] Kernel and processor\n'

printf 'Kernel release: '
uname -r

printf 'Processor architecture: '
uname -m

printf 'Available processing units: '
nproc

printf '\n[5] System uptime\n'
uptime -p

printf '\n[6] Memory utilization\n'
free -h

printf '\n[7] Root filesystem utilization\n'
df -h /

printf '\n%s\n' 'END OF REPORT'
