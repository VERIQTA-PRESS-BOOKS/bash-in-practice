#!/usr/bin/env bash

# Bash in Practice
# Project 04 — Automated Batch File Processing Utility

# Configure predictable filename discovery.

shopt -s nullglob dotglob
export LC_ALL=C

# Select the batch workspace.

root=${BATCH_ROOT:-.}

if ! cd -P -- "$root"; then
    exit 3
fi

# Validate the required directories.

for dir in incoming processed rejected logs
do
    if [[ ! -d $dir || -L $dir ]]; then
        printf 'Invalid directory: %s\n' "$dir" >&2
        exit 3
    fi
done

# Validate directory access.

if [[ ! -r incoming || ! -x incoming ||
      ! -w processed || ! -x processed ||
      ! -w rejected || ! -x rejected ]]; then

    exit 3
fi

# Reject unsafe logging destinations.

if [[ -L logs/batch-processing.log ||
      ( -e logs/batch-processing.log &&
        ! -f logs/batch-processing.log ) ]]; then

    exit 3
fi

# Open the event log.

if ! exec 3>>logs/batch-processing.log; then
    exit 3
fi

# Initialize processing counters.

seen=0
processed=0
rejected=0
skipped=0
conflicts=0
failed=0

# Begin batch processing.

for entry in incoming/*
do
    seen=$((seen + 1))

    name=${entry##*/}
    reason=
    outcome=
    destination=

    # Validate the filesystem object and extension.

    if [[ -L $entry ||
          ! -f $entry ||
          $name != *.log ]]; then

        outcome=SKIPPED
        reason=unsupported

    elif [[ ! -r $entry ]]; then

        outcome=FAILED
        reason=unreadable

    else

        # Validate report contents.

        if [[ ! -s $entry ]]; then

            destination=rejected
            reason=empty

        else

            header=

            if IFS= read -r header < "$entry"; then

                if [[ $header == REPORT_VERSION=1 ]]; then
                    destination=processed
                    reason=valid
                else
                    destination=rejected
                    reason=invalid-header
                fi

            else

                outcome=FAILED
                reason=header-read-failed

            fi
        fi

        # Process files that have a classification.

        if [[ -n $destination ]]; then

            target=$destination/$name

            # Reject unsafe destination objects.

            if [[ -L $target ||
                  ( -e $target && ! -f $target ) ]]; then

                outcome=CONFLICT
                reason=unsafe-destination

            elif [[ -e $target ]]; then

                # Compare existing destination contents.

                cmp -s -- "$entry" "$target"
                comparison=$?

                case $comparison in
                    0)
                        outcome=SKIPPED
                        reason=already-processed
                        ;;
                    1)
                        outcome=CONFLICT
                        reason=different-content
                        ;;
                    *)
                        outcome=FAILED
                        reason=comparison-failed
                        ;;
                esac

            elif temporary=$(mktemp -- \
                "$destination/.batch.XXXXXXXX"); then

                # Copy and publish without overwriting.

                if cp -- "$entry" "$temporary" &&
                   ln -T -- "$temporary" "$target"; then

                    if [[ $destination == processed ]]; then
                        outcome=PROCESSED
                    else
                        outcome=REJECTED
                    fi

                else

                    outcome=FAILED
                    reason=copy-or-publication-failed

                fi

                # Remove the temporary filename.

                if ! rm -- "$temporary"; then
                    outcome=FAILED
                    reason=temporary-cleanup-failed
                fi

            else

                outcome=FAILED
                reason=temporary-creation-failed

            fi
        fi
    fi

    # Update exactly one outcome counter.

    case $outcome in
        PROCESSED)
            processed=$((processed + 1))
            ;;
        REJECTED)
            rejected=$((rejected + 1))
            ;;
        SKIPPED)
            skipped=$((skipped + 1))
            ;;
        CONFLICT)
            conflicts=$((conflicts + 1))
            ;;
        FAILED)
            failed=$((failed + 1))
            ;;
    esac

    # Generate the event timestamp.

    if ! timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ'); then
        exit 3
    fi

    # Preserve the processing event.

    if ! printf \
        '%s outcome=%s reason=%s file=%q\n' \
        "$timestamp" \
        "$outcome" \
        "$reason" \
        "$name" >&3; then

        exit 3
    fi

    # Display the individual processing result.

    printf 'outcome=%s reason=%s file=%q\n' \
        "$outcome" \
        "$reason" \
        "$name"

done

# Generate the final batch summary.

printf \
    'SUMMARY seen=%s processed=%s rejected=%s skipped=%s conflicts=%s failed=%s\n' \
    "$seen" \
    "$processed" \
    "$rejected" \
    "$skipped" \
    "$conflicts" \
    "$failed"

# Return the overall batch result.

if (( conflicts + failed > 0 )); then
    exit 2

elif (( rejected > 0 )); then
    exit 1

else
    exit 0
fi
