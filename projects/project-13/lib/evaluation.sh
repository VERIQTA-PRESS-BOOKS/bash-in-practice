#!/usr/bin/env bash

evaluate_inventory() {
    local response=$1

    jq \
        --slurpfile policies "$POLICY" '

        $policies[0] as $p |

        def finding(
            $id;
            $observed;
            $expected;
            $state;
            $message
        ):
            {
                id: $id,
                observed: $observed,
                expected: $expected,
                state: $state,
                message: $message
            };

        . as $inventory |

        [
            finding(
                "os_allowed";
                .os.id;
                $p.allowed_os_ids;

                (
                    if .os.id == null then
                        "UNKNOWN"
                    elif (
                        .os.id as $os |
                        $p.allowed_os_ids |
                        index($os)
                    ) != null then
                        "PASS"
                    else
                        "FAIL"
                    end
                );

                "Operating system policy"
            ),

            finding(
                "minimum_cpu";
                .logical_cpus;
                $p.minimum_logical_cpus;

                (
                    if .logical_cpus == null then
                        "UNKNOWN"
                    elif .logical_cpus >=
                         $p.minimum_logical_cpus then
                        "PASS"
                    else
                        "FAIL"
                    end
                );

                "Minimum logical CPU requirement"
            ),

            finding(
                "minimum_memory";
                .memory_mib;
                $p.minimum_memory_mib;

                (
                    if .memory_mib == null then
                        "UNKNOWN"
                    elif .memory_mib >=
                         $p.minimum_memory_mib then
                        "PASS"
                    else
                        "FAIL"
                    end
                );

                "Minimum memory requirement in MiB"
            ),

            finding(
                "root_capacity";
                .root_filesystem.usage_percent;
                $p.maximum_root_usage_percent;

                (
                    if .root_filesystem == null then
                        "UNKNOWN"
                    elif .root_filesystem.usage_percent <=
                         $p.maximum_root_usage_percent then
                        "PASS"
                    else
                        "FAIL"
                    end
                );

                "Maximum root filesystem utilization"
            ),

            (
                $p.required_services[] as $required |

                (
                    if $inventory.services == null then
                        null
                    else
                        (
                            $inventory.services |
                            map(
                                select(.name == $required)
                            ) |
                            .[0]
                        )
                    end
                ) as $service |

                finding(
                    ("service:" + $required);
                    ($service.active // null);
                    "active";

                    (
                        if $inventory.services == null or
                           $service == null or
                           $service.active == null then
                            "UNKNOWN"
                        elif $service.active == "active" then
                            "PASS"
                        else
                            "FAIL"
                        end
                    );

                    "Required service active state"
                )
            )
        ] as $findings |

        {
            state: (
                if any($findings[]; .state == "FAIL") then
                    "FAIL"
                elif any($findings[]; .state == "UNKNOWN") then
                    "UNKNOWN"
                else
                    "PASS"
                end
            ),

            complete: (
                all($findings[]; .state != "UNKNOWN")
            ),

            findings: $findings
        }

    ' "$response"
}
