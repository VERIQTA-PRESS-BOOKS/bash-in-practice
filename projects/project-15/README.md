# Project 15 · CI/CD Deployment Verification and Rollback System

Build a versioned release, verify it on loopback, and stop the lab process. Start with [`bin/deployctl`](bin/deployctl).

## Run the lab

From the repository root, run:

```bash
cd projects/project-15
./bin/build-release 1.0.0 healthy
./bin/deployctl deploy artifacts/release-1.0.0.tar.gz "$(cat artifacts/release-1.0.0.tar.gz.sha256)"
./bin/deployctl verify
./bin/deployctl stop
```

The baseline runs on loopback in the lab. Build and deploy commands create persistent lab state, so start from a clean project copy when repeating the initial installation.

## Verify the project

From this project directory:

```bash
./fixtures/create-releases.sh
./tests/test-deployctl.sh
```

[Fixture application](application/server.py) · [Release builder](bin/build-release) · [Deployment policy](config/deployment.json)

The regression suite uses a separate runtime and port. Its fixture builder expects a fresh set of 2.x release artifacts.

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
