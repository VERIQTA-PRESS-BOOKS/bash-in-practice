#!/usr/bin/env bash

evaluate_rule() {
    local rule=$1

    local type
    local path
    local key
    local resolution
    local mode
    local observed
    local evaluation

    type=$(jq -r '.type' <<< "$rule") ||
        return 1

    path=$(jq -r '.path' <<< "$rule") ||
        return 1

    RESULT_STATE=ERROR
    RESULT_REASON=inspection_not_completed
    RESULT_OBSERVED=null

    resolve_resource "$path"
    resolution=$?

    case $resolution in
        0)
            ;;
        1)
            RESULT_STATE=FAIL
            RESULT_REASON=resource_missing
            return 0
            ;;
        *)
            RESULT_REASON=unsafe_or_unavailable_resource
            return 0
            ;;
    esac

    case $type in
        file_exists)
            RESULT_OBSERVED=true
            RESULT_STATE=PASS
            RESULT_REASON=required_file_present
            ;;

        file_mode)
            mode=$(stat -c '%a' -- "$RESOURCE") ||
                return 0

            printf -v mode '%04d' "$mode"

            RESULT_OBSERVED=$(
                jq -cn --arg mode "$mode" '$mode'
            ) || return 1

            if jq -e \
                --arg mode "$mode" \
                '.expected == $mode' \
                <<< "$rule" >/dev/null
            then
                RESULT_STATE=PASS
                RESULT_REASON=approved_file_mode
            else
                RESULT_STATE=FAIL
                RESULT_REASON=unexpected_file_mode
            fi
            ;;

        json_equals|json_range)
            if ! single_json_document "$RESOURCE"; then
                RESULT_REASON=invalid_or_unreadable_json
                return 0
            fi

            key=$(jq -c '.key' <<< "$rule") ||
                return 1

            evaluation=$(
                jq -c \
                    --argjson key "$key" \
                    '
                    def locate($parts):
                        if ($parts | length) == 0 then
                            {found: true, value: .}
                        elif type != "object" then
                            {found: false, value: null}
                        elif has($parts[0]) then
                            .[$parts[0]] |
                            locate($parts[1:])
                        else
                            {found: false, value: null}
                        end;

                    locate($key)
                    ' -- "$RESOURCE"
            ) || {
                RESULT_REASON=json_inspection_failed
                return 0
            }

            if ! jq -e '.found' \
                <<< "$evaluation" >/dev/null
            then
                RESULT_STATE=FAIL
                RESULT_REASON=configuration_key_missing
                return 0
            fi

            observed=$(jq -c '.value' <<< "$evaluation") ||
                return 1

            # Do not publish arbitrary configuration values.
            # Record their type and evaluation result instead.

            RESULT_OBSERVED=$(
                jq -cn \
                    --argjson value "$observed" \
                    '{value_type: ($value | type), redacted: true}'
            ) || return 1

            if [[ $type == json_equals ]]; then

                if jq -e \
                    --argjson observed "$observed" \
                    '.expected == $observed' \
                    <<< "$rule" >/dev/null
                then
                    RESULT_STATE=PASS
                    RESULT_REASON=approved_configuration_value
                else
                    RESULT_STATE=FAIL
                    RESULT_REASON=unexpected_configuration_value
                fi

            else

                if ! jq -e 'type == "number"' \
                    <<< "$observed" >/dev/null
                then
                    RESULT_STATE=FAIL
                    RESULT_REASON=configuration_type_mismatch

                elif jq -e \
                    --argjson observed "$observed" \
                    '
                    $observed >= .minimum and
                    $observed <= .maximum
                    ' <<< "$rule" >/dev/null
                then
                    RESULT_STATE=PASS
                    RESULT_REASON=value_within_approved_range
                else
                    RESULT_STATE=FAIL
                    RESULT_REASON=value_outside_approved_range
                fi
            fi
            ;;

        *)
            RESULT_REASON=unsupported_rule_type
            return 1
            ;;
    esac
}
