# Project 07 · Automated Backup and Recovery Verification System

Create, list, and verify a backup of a synthetic service dataset. Start with [`bin/backupctl`](bin/backupctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-07
mkdir -p -m 700 repository recovery evidence logs
./fixtures/prepare-source.sh
./bin/backupctl create
./bin/backupctl list
```

The list contains the completed backup ID. Use that ID with the book’s verify and restore exercises. The regression suite includes a controlled restoration.

## Verify the project

From this project directory:

```bash
./tests/test-backupctl.sh
```

Git omits empty directories. Run the fixture preparation command before the restore exercise.

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
