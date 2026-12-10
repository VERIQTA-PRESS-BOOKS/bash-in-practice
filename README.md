# Bash in Practice

Code and practice labs for *Bash in Practice* by Ann Ogechi Felix, published by VERIQTA PRESS.

## Start here

1. **Set up the lab.** Use Ubuntu 24.04 LTS with Bash 5.2 or later. Run the exercises as a regular user in a disposable VM. Follow [Build your own Bash lab](resources/setup.md) to create and install the VM, verify it, and add project-specific services.

   ```bash
   sudo apt update
   sudo apt install git python3 jq curl shellcheck bats gawk file rsync openssh-client iproute2 procps psmisc ca-certificates
   ```

2. **Clone the companion and check the tools.**

   ```bash
   git clone https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice.git
   cd bash-in-practice
   bash scripts/check-environment.sh
   ```

   The check lists the available tools and names any that are missing.

3. **Run a chapter example.** From the repository root, try Chapter 1. Expect your Bash version, current directory, and the location of `printf`.

   ```bash
   (cd chapters/chapter-01 && bash lab.sh)
   ```

4. **Run a project.** From the repository root, try Project 01. The command saves a system information report inside that project directory.

   ```bash
   (cd projects/project-01 &&
       ./collect-system-info.sh > system-report.txt &&
       head -n 18 system-report.txt)
   ```

   Keep host information in your lab or redact it before sharing the report.

## Find your chapter or project

Use the number printed in your book to open the matching lab. Each project README gives the setup, files to copy, expected result, and validation command.

- **Part I · Bash and Shell Scripting Fundamentals**
  - Chapters [1 · Bash and the shell](chapters/chapter-01/), [2 · Scripts](chapters/chapter-02/), [3 · Variables and quoting](chapters/chapter-03/), [4 · Redirection and pipelines](chapters/chapter-04/)
  - Projects [01 · System information](projects/project-01/), [02 · Configuration generator](projects/project-02/)
- **Part II · Programming with Bash**
  - Chapters [5 · Statuses and conditions](chapters/chapter-05/), [6 · Loops](chapters/chapter-06/), [7 · Functions](chapters/chapter-07/), [8 · Arrays](chapters/chapter-08/), [9 · CLI arguments](chapters/chapter-09/)
  - Projects [03 · Disk monitoring](projects/project-03/), [04 · Batch processing](projects/project-04/), [05 · Logging](projects/project-05/), [06 · Command-line application](projects/project-06/)
- **Part III · Working with Linux Systems and Data**
  - Chapters [10 · Filesystems](chapters/chapter-10/), [11 · Text processing](chapters/chapter-11/), [12 · Patterns and regex](chapters/chapter-12/), [13 · Processes and signals](chapters/chapter-13/), [14 · Environment and portability](chapters/chapter-14/)
  - Projects [07 · Backup and recovery](projects/project-07/), [08 · Log analysis](projects/project-08/), [09 · Concurrent tasks](projects/project-09/)
- **Part IV · Reliable and Secure Bash Engineering**
  - Chapters [15 · Error handling](chapters/chapter-15/), [16 · Testing and security](chapters/chapter-16/)
  - Projects [10 · Configuration compliance](projects/project-10/), [11 · Testing framework](projects/project-11/)
- **Part V · Bash in Real Engineering Environments**
  - Chapters [17 · System administration](chapters/chapter-17/), [18 · Networking and APIs](chapters/chapter-18/), [19 · CI/CD and containers](chapters/chapter-19/), [20 · Production automation](chapters/chapter-20/)
  - Projects [12 · Server health](projects/project-12/), [13 · Remote inventory](projects/project-13/), [14 · API monitoring](projects/project-14/), [15 · Deployment and rollback](projects/project-15/)
  - [Chapter 20 capstone · Server Operations Toolkit](capstone/)

- [Reading order](resources/book-map.md) shows where each project falls between the chapters.
- [Back-matter practice](resources/reference.md) pairs BM-01 through BM-11 and the Technical Index with exercises and references.

## Turn a project into portfolio work

- [Build your own Bash lab](resources/setup.md) and save a clean starting point.
- [Plan a project extension](resources/portfolio.md), test it, and collect evidence you can explain in an interview.
- Use the [project README template](resources/portfolio-readme-template.md) to make your own repository reproducible.

## Copy a file or check your work

- **Copy a command.** Open the lab README and copy its fenced command block. Start in the directory named above the block.
- **Copy a script or fixture.** Open the linked file and use GitHub’s **Raw** view to copy just the file contents. Put it at the path shown in the lab instructions.
- **Check one lab.** Run these from the repository root. Substitute the number you are working on. The checker uses a temporary copy, prepares the fixtures, and prints `PASS` on success.

  ```bash
  bash scripts/verify-labs.sh chapter 4
  bash scripts/verify-labs.sh project 7
  bash scripts/verify-labs.sh capstone
  ```

- **Check the whole companion.** Run the same suite used by [GitHub Actions](https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice/actions).

  ```bash
  bash scripts/verify-labs.sh all
  ```

- **Check the loopback ports.** Chapter 18 and Project 14 use port `8080`. Project 15 uses port `18090`. Stop any fixture you started manually before running the checker for those labs.
- **Investigate a failure.** Compare the exit status and saved report with the lab README, then use [Troubleshooting](resources/troubleshooting.md) to narrow down the cause.

[VERIQTA PRESS](https://veriqtapress.com)
