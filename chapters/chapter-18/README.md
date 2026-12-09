# Chapter 18 · Networking, APIs, Remote Systems, and Cloud Automation

Separate curl execution status from the HTTP response status. Open [lab.sh](lab.sh) to read or copy the runnable example.

From the repository root, start the loopback fixture in one terminal:

```bash
python3 projects/project-14/fixtures/api-server.py
```

In another terminal, run:

```bash
cd chapters/chapter-18
bash -n lab.sh
bash lab.sh
```

**Try it:** Start the Project 14 fixture in a separate terminal first. Its unavailable endpoint returns HTTP 503.

When you finish, stop the fixture with Ctrl+C in the first terminal.
