# Bash in Practice

Companion files for *Bash in Practice* by Ann Ogechi Felix, published by VERIQTA PRESS.

Use the book for the explanations and worked steps. Use this repository to copy commands, inspect complete files, run fixtures, and check your results.

## Start here

Use Ubuntu 24.04 LTS with Bash 5.2 or later in a disposable lab. If you are setting up a new machine, follow [Lab setup](resources/setup.md) first.

```bash
git clone https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice.git
cd bash-in-practice
bash scripts/check-environment.sh
```

| If you are reading… | Open… |
| --- | --- |
| Front matter and environment setup | [Lab setup](resources/setup.md) |
| Chapters 1–20 | [Chapter labs](chapters/) |
| Projects 01–15 | [Project labs](projects/) |
| The integrated Chapter 20 toolkit | [Capstone](capstone/) |
| Back matter and the Technical Index | [Reference exercises and lookups](resources/reference.md) |

Follow the [book map](resources/book-map.md) to see where each project falls between the chapters.

## Copy and run a lab

Open the matching README. Use its fenced command block as your starting point. Each command block states its starting directory. Open a script or configuration by name and select **Raw** in GitHub when you need the file without the page interface.

Run your first example from the repository root:

```bash
cd chapters/chapter-01
bash lab.sh
```

Run your first project from the repository root:

```bash
cd projects/project-01
./collect-system-info.sh > system-report.txt
head -n 18 system-report.txt
```

The generated report contains local host information. Keep it in your lab or redact it before sharing. Use [troubleshooting](resources/troubleshooting.md) when your result differs from the expected outcome.

[VERIQTA PRESS](https://veriqtapress.com)
