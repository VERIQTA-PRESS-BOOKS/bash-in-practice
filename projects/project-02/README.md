# Project 02 · Interactive Configuration Generator

Generate an application configuration from validated input. Start with [`generate-config.sh`](generate-config.sh).

## Run the lab

From the repository root, run:

```bash
cd projects/project-02
./generate-config.sh < fixtures/development-input.txt
cmp config/application.conf tests/expected-development.conf
```

The generator prints prompts to stderr. The saved configuration matches the development fixture when cmp is silent.

## Verify the project

From this project directory:

```bash
./generate-config.sh < fixtures/testing-input.txt
cmp config/application.conf tests/expected-testing.conf
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
