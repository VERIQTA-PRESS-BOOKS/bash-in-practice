# Project 10 · Configuration Validation and Compliance Tool

Evaluate a policy against a disposable fixture tree. Start with [`bin/configctl`](bin/configctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-10
./fixtures/create-lab.sh lab
./bin/configctl validate policies/production.json
./bin/configctl scan policies/production.json lab
```

The generated tree gives you a baseline for the book’s policy and drift experiments.

## Verify the project

From this project directory:

```bash
./tests/test-configctl.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
