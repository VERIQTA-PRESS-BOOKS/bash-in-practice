# Project 11 · Automated Bash Testing Framework

Discover test cases and run them in separate working directories. Start with [`bin/testctl`](bin/testctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-11
./bin/testctl list tests/cases
./bin/testctl run tests/cases --timeout 15
```

The normal cases pass; the framework verification below also checks controlled failure, skip, error, and timeout cases.

## Verify the project

From this project directory:

```bash
./tests/verify-framework.sh
```

With ShellCheck and Bats installed, run `./bin/validate-project` for the full validation gate. See [the example workflow](.github/workflows/validate.yml) for a standalone project checkout.

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
