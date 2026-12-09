#!/usr/bin/env bash

# Generate a configuration file from interactive input.
# Bash in Practice — Project 02.

config_file="config/application.conf"

printf '\n%s\n' 'APPLICATION CONFIGURATION GENERATOR' >&2
printf '%s\n\n' '===================================' >&2

printf 'Application name: ' >&2
IFS= read -r app_name

printf 'Deployment environment: ' >&2
IFS= read -r app_env

printf 'Listening address: ' >&2
IFS= read -r app_host

printf 'Application port: ' >&2
IFS= read -r app_port

printf 'Logging level: ' >&2
IFS= read -r log_level

printf 'Data directory: ' >&2
IFS= read -r data_dir

mkdir -p config

cat > "$config_file" <<EOF
APP_NAME=${app_name}
APP_ENV=${app_env}
APP_HOST=${app_host}
APP_PORT=${app_port}
LOG_LEVEL=${log_level}
DATA_DIR=${data_dir}
EOF

printf '\nConfiguration destination: %s\n' \
    "$config_file" >&2

printf 'Generated configuration:\n\n' >&2

cat "$config_file"
