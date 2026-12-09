# Project 03 · Disk Usage Monitoring and Alerting Tool

Classify filesystem utilization and test boundary values. Start with [`disk-monitor.sh`](disk-monitor.sh).

## Run the lab

From the repository root, run:

```bash
cd projects/project-03
mkdir -p logs
./disk-monitor.sh
```

A live reading can be OK, WARNING, or CRITICAL. Run the tests to exercise controlled readings independently of your machine.

## Verify the project

From this project directory:

```bash
./tests/test-monitor.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
