# Project 14 · API Health Monitoring and Reporting System

Compare transport, HTTP, response-validation, and application-health results. Start with [`bin/apimon`](bin/apimon).

## Run the lab

From the repository root, start the fixture in one terminal:

```bash
python3 projects/project-14/fixtures/api-server.py
```

In a second terminal at the repository root, run:

```bash
cd projects/project-14
./bin/apimon validate
./bin/apimon check inventory
APIMON_LAB_TOKEN=lab-demo-token ./bin/apimon run --jobs 3 --format json
```

The inventory check is healthy. The mixed baseline includes failures and returns exit 2. The token shown here belongs to the local fixture.

## Verify the project

From this project directory:

```bash
./tests/test-apimon.sh
```

[Fixture server](fixtures/api-server.py) · [Endpoint configuration](config/endpoints.json)

Restart the fixture before repeating the transient-failure example to reset its request counter. Stop it with Ctrl+C after the tests.

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
