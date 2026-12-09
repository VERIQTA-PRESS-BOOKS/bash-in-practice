# Project 06 · Professional Command-Line Application

Use a modular CLI with text and JSON output. Start with [`bin/opsctl`](bin/opsctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-06
./bin/opsctl --help
./bin/opsctl --format json system info
```

The JSON report appears on stdout. The help command lists configuration, disk, and report operations.

## Verify the project

From this project directory:

```bash
./tests/test-opsctl.sh
```

The local CLI includes the logging library from Project 05.

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
