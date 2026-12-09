# Project 13 · Remote Server Inventory and Audit System

Run an inventory and policy audit against local fixtures. Start with [`bin/auditctl`](bin/auditctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-13
./fixtures/create-fixtures.sh
./bin/auditctl validate --inventory fixtures/baseline/servers.json
./bin/auditctl run --inventory fixtures/baseline/servers.json --fixture fixtures/baseline
```

The baseline fixture includes both policy violations and incomplete collection. The last command is expected to return exit 1. The live SSH exercise requires machines and credentials assigned to your own lab.

## Verify the project

From this project directory:

```bash
./tests/test-auditctl.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
