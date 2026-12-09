#!/usr/bin/env bash

check_filesystems() {
    local path
    local blocks
    local inodes

    local paths_file="$RUN_WORK/filesystems.list"

    jq -r '.filesystems[]' "$POLICY" \
        > "$paths_file" ||
        fatal 5 "Cannot read filesystem policy"

    while IFS= read -r path
    do
        if blocks=$(provider_disk "$path" blocks) &&
           [[ $blocks =~ ^[0-9]+$ ]]
        then
            evaluate_high disk "$path" "$blocks" \
                percent "Filesystem block utilization"
        else
            emit_unknown disk "$path" percent \
                "Filesystem block measurement unavailable"
        fi

        if inodes=$(provider_disk "$path" inodes) &&
           [[ $inodes =~ ^[0-9]+$ ]]
        then
            evaluate_high inodes "$path" "$inodes" \
                percent "Filesystem inode utilization"
        else
            emit_unknown inodes "$path" percent \
                "Filesystem inode measurement unavailable"
        fi

    done < "$paths_file"
}
