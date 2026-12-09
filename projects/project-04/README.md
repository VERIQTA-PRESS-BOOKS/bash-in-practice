# Project 04 · Automated Batch File Processing Utility

Process a controlled batch of incoming files and inspect the results. Start with [`batch-processor.sh`](batch-processor.sh).

## Run the lab

From the repository root, run:

```bash
cd projects/project-04
mkdir -p incoming processed rejected logs
./fixtures/create-fixtures.sh
./batch-processor.sh
```

The fixture directory includes accepted and rejected inputs. Exit 1 is expected for this mixed batch. Review the resulting summary and the files written under the project workspace.

## Verify the project

From this project directory:

```bash
./tests/test-batch.sh
```

[All projects](../) · [Lab setup and troubleshooting](../../resources/)
