# Project 08 · Application Log Analysis Engine

Normalize JSON Lines and compare normal and incident datasets. Start with [`bin/logctl`](bin/logctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-08
./fixtures/generate-fixtures.sh
./bin/logctl validate fixtures/normal/application.jsonl
./bin/logctl summary fixtures/incident/application.jsonl
```

Normal validation reports 20 valid records. The incident summary aggregates application events.

## Verify the project

From this project directory:

```bash
./tests/test-logctl.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
