# Bash in Practice

Code and practice labs for *Bash in Practice* by Ann Ogechi Felix, published by VERIQTA PRESS.

## Start here

1. **Set up the lab.** Use Ubuntu 24.04 LTS with Bash 5.2 or later. Run the exercises as a regular user in a disposable VM. Follow [Build your own Bash lab](resources/setup.md) to create and install the VM, verify it, and prepare for chapter exercises.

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

## Find your chapter

Use the number printed in your book to open the matching lab. Open the chapter README for the commands and files used in the lab.

- **Part I · Bash and Shell Scripting Fundamentals**
  - Chapters [1 · Bash and the shell](chapters/chapter-01/), [2 · Scripts](chapters/chapter-02/), [3 · Variables and quoting](chapters/chapter-03/), [4 · Redirection and pipelines](chapters/chapter-04/)
- **Part II · Programming with Bash**
  - Chapters [5 · Statuses and conditions](chapters/chapter-05/), [6 · Loops](chapters/chapter-06/), [7 · Functions](chapters/chapter-07/), [8 · Arrays](chapters/chapter-08/), [9 · CLI arguments](chapters/chapter-09/)
- **Part III · Working with Linux Systems and Data**
  - Chapters [10 · Filesystems](chapters/chapter-10/), [11 · Text processing](chapters/chapter-11/), [12 · Patterns and regex](chapters/chapter-12/), [13 · Processes and signals](chapters/chapter-13/), [14 · Environment and portability](chapters/chapter-14/)
- **Part IV · Reliable and Secure Bash Engineering**
  - Chapters [15 · Error handling](chapters/chapter-15/), [16 · Testing and security](chapters/chapter-16/)
- **Part V · Bash in Real Engineering Environments**
  - Chapters [17 · System administration](chapters/chapter-17/), [18 · Networking and APIs](chapters/chapter-18/), [19 · CI/CD and containers](chapters/chapter-19/), [20 · Production automation](chapters/chapter-20/)
  - [Chapter 20 capstone · Server Operations Toolkit](capstone/)

- [Reading order](resources/book-map.md) lists the chapter labs and capstone in book order.
- [Practice with the book’s references](resources/reference.md) links to runnable examples and documentation.

## Turn a chapter lab into portfolio work

- [Build your own Bash lab](resources/setup.md) and save a clean starting point.
- [Plan a lab extension](resources/portfolio.md), test it, and collect evidence you can explain in an interview.
- Use the [portfolio README template](resources/portfolio-readme-template.md) to make your own repository reproducible.

## Copy a file or check your work

- **Copy a command.** Open the lab README and copy its fenced command block. Start in the directory named above the block.
- **Copy a script or fixture.** Open the linked file and use GitHub’s **Raw** view to copy just the file contents. Put it at the path shown in the lab instructions.
- **Check one lab.** Run these from the repository root. Substitute the number you are working on. The checker uses a temporary copy, prepares the fixtures, and prints `PASS` on success.

  ```bash
  bash scripts/verify-labs.sh chapter 4
  bash scripts/verify-labs.sh capstone
  ```

- **Check the whole companion.** Run the same suite used by [GitHub Actions](https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice/actions).

  ```bash
  bash scripts/verify-labs.sh all
  ```

- **Check the loopback port.** Chapter 18 uses port `8080`. Stop its fixture before running the checker if you started it manually.
- **Investigate a failure.** Compare the exit status and saved report with the lab README, then use [Troubleshooting](resources/troubleshooting.md) to narrow down the cause.

[VERIQTA PRESS](https://veriqtapress.com)

## License

The original code, fixtures, configuration, and supporting documentation in this companion edition are available under the [MIT License](LICENSE). Keep the copyright and license notices when distributing copies or substantial portions of these materials.

The separately published *Bash in Practice* book is copyright © 2027 Ann Ogechi Felix and is governed by its own copyright notice.
