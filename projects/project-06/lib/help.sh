# Bash in Practice
# Project 06 — Application help interface

show_help() {
    cat <<'EOF'
opsctl — Linux Infrastructure Command-Line Utility

USAGE:
    opsctl [GLOBAL OPTIONS] COMMAND SUBCOMMAND [OPTIONS]

GLOBAL OPTIONS:
    -h, --help          Display application help
    -V, --version       Display application version
    -f, --format FORMAT Select text or json output
    -v, --verbose       Enable DEBUG diagnostics
    -q, --quiet         Suppress routine diagnostics
    --log-file FILE     Append events to a log file
    --                  End global option processing

COMMANDS:
    system info         Collect system information
    disk check          Evaluate filesystem utilization
    config validate     Validate an application configuration
    report generate     Generate a JSON infrastructure report

EXAMPLES:
    opsctl system info

    opsctl --format json system info

    opsctl disk check --path / --threshold 80

    opsctl config validate --file application.conf

    opsctl report generate --output report.json

EXIT STATUSES:
    0  Successful operation
    1  Unhealthy or invalid assessment
    2  Invalid command-line usage
    3  Unavailable resource or dependency
    4  Internal execution or output failure

Global options must precede the command name.
EOF
}

show_system_help() {
    cat <<'EOF'
USAGE:
    opsctl system info

Collect the hostname, kernel release, machine architecture,
current user and UTC collection timestamp.

OPTIONS:
    -h, --help    Display this help
EOF
}

show_disk_help() {
    cat <<'EOF'
USAGE:
    opsctl disk check [OPTIONS]

OPTIONS:
    -p, --path PATH           Filesystem path (default: /)
    -t, --threshold PERCENT   Threshold (default: 80)
    -h, --help                Display this help

The assessment returns status 1 when filesystem utilization
is greater than or equal to the configured threshold.
EOF
}

show_config_help() {
    cat <<'EOF'
USAGE:
    opsctl config validate --file FILE

OPTIONS:
    -i, --file FILE    Configuration file to validate
    -h, --help         Display this help

The configuration is treated as data, not executable shell code.
EOF
}

show_report_help() {
    cat <<'EOF'
USAGE:
    opsctl report generate --output FILE [--force]

OPTIONS:
    -o, --output FILE    Destination JSON report
    --force              Authorize replacement of an existing file
    -h, --help           Display this help

Reports contain system information and root filesystem utilization.
EOF
}
