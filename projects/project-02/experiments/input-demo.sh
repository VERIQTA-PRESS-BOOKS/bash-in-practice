#!/usr/bin/env bash

printf 'Enter application name: ' >&2

IFS= read -r app_name

printf 'APP_NAME=%s\n' "$app_name"
