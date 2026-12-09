#!/usr/bin/env bash

# Project 05 — Backup demonstration consumer

script_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 2

project_dir=$(dirname -- "$script_dir")

source "$project_dir/lib/logger.sh" || exit 2

source_file=${1:-"$project_dir/fixtures/application.conf"}

backup_dir="$project_dir/backups"

log_file=${BACKUP_LOG:-"$project_dir/logs/backup-demo.log"}

level=${LOG_LEVEL:-INFO}

if ! log_init backup-demo "$level" "$log_file"; then
    exit 2
fi

operation_status=0
logging_failed=0
temporary=
destination=

log_info "Backup operation started" || logging_failed=1

# Validate the source.

if [[ -L $source_file ||
      ! -f $source_file ||
      ! -r $source_file ]]; then

    log_error "Invalid or unreadable backup source" ||
        logging_failed=1

    operation_status=1

elif [[ ! -d $backup_dir || -L $backup_dir ]]; then

    log_error "Invalid backup directory" || logging_failed=1

    operation_status=1

else

    name=${source_file##*/}

    if ! timestamp=$(date -u '+%Y%m%dT%H%M%SZ'); then

        log_error "Backup timestamp generation failed" ||
            logging_failed=1

        operation_status=1

    elif ! temporary=$(mktemp -- "$backup_dir/.backup.XXXXXXXX"); then

        log_error "Temporary backup creation failed" ||
            logging_failed=1

        operation_status=1

    else

        suffix=${temporary##*.}

        destination="$backup_dir/$name.$timestamp.$suffix.bak"

        log_debug "Temporary backup created: $temporary" ||
            logging_failed=1

        if ! cp -- "$source_file" "$temporary"; then

            log_error "Backup copy failed" || logging_failed=1
            operation_status=1

        elif ! cmp -s -- "$source_file" "$temporary"; then

            log_error "Backup content verification failed" ||
                logging_failed=1

            operation_status=1

        elif ! ln -T -- "$temporary" "$destination"; then

            log_error "Backup publication failed" ||
                logging_failed=1

            operation_status=1

        else

            log_info "Backup published: $destination" ||
                logging_failed=1

        fi

        if ! rm -- "$temporary"; then

            log_error "Temporary backup cleanup failed" ||
                logging_failed=1

            operation_status=1

        fi
    fi
fi

log_info "Backup operation completed: status=$operation_status" ||
    logging_failed=1

log_close || logging_failed=1

if (( logging_failed != 0 )); then
    exit 2
fi

exit "$operation_status"
