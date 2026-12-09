# Project 12 · Linux Server Health Assessment System

Assess synthetic server health without changing machine resources. Start with [`bin/healthctl`](bin/healthctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-12
./fixtures/create-fixtures.sh
./bin/healthctl assess --fixture fixtures/healthy --format json
```

The generated report is healthy. The regression tests cover warning, critical, and incomplete observations.

## Verify the project

From this project directory:

```bash
./tests/test-healthctl.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
