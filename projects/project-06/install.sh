#!/usr/bin/env bash

# Project 06 — User-local installation

umask 077

project_dir=$(
    cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" &&
    pwd -P
) || exit 1

install_parent="$HOME/.local/share"
install_dir="$install_parent/opsctl-1.0.0"
bin_dir="$HOME/.local/bin"
link="$bin_dir/opsctl"

staging=
published=0
completed=0

cleanup_installation() {
    if [[ -n $staging && -d $staging ]]; then
        rm -rf -- "$staging"
    fi

    if (( published == 1 && completed == 0 )); then
        rm -rf -- "$install_dir"
    fi
}

trap cleanup_installation EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -e $install_dir || -L $install_dir ||
      -e $link || -L $link ]]; then

    printf 'Installation destination already exists\n' >&2
    exit 1
fi

mkdir -p -- "$install_parent" "$bin_dir" ||
    exit 1

staging=$(mktemp -d "$install_parent/.opsctl-install.XXXXXXXX") ||
    exit 1

cp -R -- \
    "$project_dir/bin" \
    "$project_dir/lib" \
    "$project_dir/commands" \
    "$staging/" || exit 1

chmod u+x "$staging/bin/opsctl" ||
    exit 1

"$staging/bin/opsctl" --version ||
    exit 1

# GNU mv -n can return success without moving the source.
# Verify that the staging directory was actually published.

mv -nT -- "$staging" "$install_dir" ||
    exit 1

if [[ -d $staging ]]; then
    printf 'Installation destination became unavailable\n' >&2
    exit 1
fi

published=1
staging=

ln -s -- "$install_dir/bin/opsctl" "$link" ||
    exit 1

completed=1

printf 'Installation completed: %s\n' "$link"
