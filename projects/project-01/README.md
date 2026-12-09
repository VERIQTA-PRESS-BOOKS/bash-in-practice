# Project 01 · Linux System Information Collector

Collect system facts as a text report. Start with [`collect-system-info.sh`](collect-system-info.sh).

## Run the lab

From the repository root, run:

```bash
cd projects/project-01
./collect-system-info.sh > system-report.txt
head -n 18 system-report.txt
```

The report identifies the host and contains a root-filesystem section. Review or redact host details before sharing it.

## Verify the project

```bash
bash -n collect-system-info.sh
grep -Fx "END OF REPORT" system-report.txt
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
