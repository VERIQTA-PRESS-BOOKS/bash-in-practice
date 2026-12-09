# Project 05 · Reusable Bash Logging Library

Source a logging library and compare its severity settings. Start with [`lib/logger.sh`](lib/logger.sh).

## Run the lab

From the repository root, run:

```bash
cd projects/project-05
mkdir -p logs
./bin/logger-demo.sh INFO
./bin/logger-demo.sh ERROR
```

Compare visible severity levels. The tests cover level filtering, invalid inputs, and output handling.

## Verify the project

From this project directory:

```bash
./tests/test-logger.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
