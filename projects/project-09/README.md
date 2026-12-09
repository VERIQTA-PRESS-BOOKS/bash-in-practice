# Project 09 · Concurrent Task Execution Manager

Run a synthetic workload with bounded concurrency. Start with [`bin/taskctl`](bin/taskctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-09
./bin/taskctl validate fixtures/normal.json
./bin/taskctl run fixtures/normal.json --jobs 3
```

The manifest validates and each task has its own evidence. Read the run directory reported by the command.

## Verify the project

From this project directory:

```bash
./tests/test-taskctl.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
