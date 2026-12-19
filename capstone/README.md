# Chapter 20 capstone · Server Operations Toolkit

Use [server-ops](bin/server-ops) to check a Linux host and publish a JSON report. Begin with the supplied local configuration. It checks disk and memory. Add optional endpoint, process, or service checks after the baseline works.

From the repository root:

```bash
cd capstone
./bin/server-ops --help
./bin/server-ops
```

The toolkit prints the path of the report. The JSON files are saved in your local `reports/` directory.

## Read a report

```bash
find reports -maxdepth 1 -type f -name 'report-*.json' -print
```

Open one of the reported paths with jq. Observe the numeric measurements, the check statuses, and the overall result. Configuration is in [server-ops.conf](config/server-ops.conf).

The report records HTTP and API check statuses. It omits the configured URLs and response bodies so credentials and private query parameters stay out of the report.

## Force a controlled failure

From the capstone directory:

```bash
printf 'DISK_THRESHOLD=0\nMEMORY_THRESHOLD=100\n' > threshold-failure.conf
./bin/server-ops --config threshold-failure.conf
status=$?
printf 'Exit status: %s\n' "$status"
```

Expect exit 1 and an unhealthy disk check. Use read-only mode for initial experiments. Enable a service restart only for a service you created for the lab. Use `--dry-run` to display the requested restart command before trying it.

If a service recovers after a requested restart, its check records `recovered`. The toolkit still returns 1 to preserve the initial failure for the caller.

## Validate

```bash
bash -n bin/server-ops
shellcheck -x -P SCRIPTDIR bin/server-ops
bats tests/server-ops.bats
```
