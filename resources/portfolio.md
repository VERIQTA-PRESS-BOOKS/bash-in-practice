# Turn a lab into a portfolio project

Choose one project you can explain and reproduce. An interviewer should be able to see what problem you worked on, what you changed, and what evidence you collected.

## 1. Start with a verified baseline

1. Pick a [project](../projects/) that fits the role you want. Project 07 is a good fit for backup and recovery, Project 12 for server health, and Project 15 for deployment verification.
2. Run the baseline in your [own lab](setup.md). From the companion root, use the matching number to run the supplied checks.

   ```bash
   bash scripts/verify-labs.sh project 7
   ```

3. Record your environment, the command you ran, and the observed result. Keep a short sample of output that contains only fixture or synthetic data.

## 2. Build an extension you can explain

1. Create a separate workspace for your own implementation.

   ```bash
   mkdir -p "$HOME/bash-portfolio/backup-recovery-lab"
   cd "$HOME/bash-portfolio/backup-recovery-lab"
   git init -b main
   ```

2. Choose one change with a measurable result. For example, add a restore check that compares the recovered contents with an expected fixture, or add a health report that distinguishes warnings from incomplete measurements.
3. Add a reproducible check for the change. Record one successful case and one controlled failure. Keep the exact commands and their exit statuses.
4. Credit *Bash in Practice* and link to the original companion. Check the permissions that apply before publishing any reused source. You can publish your own write-up and implementation with a link to the exercise.

## 3. Prepare your project for GitHub

- Start with the [project README template](portfolio-readme-template.md).
- Include your lab prerequisites, runnable commands, expected results, and how you verified your change.
- Use synthetic data. Review `git status --short` before committing and leave credentials, private keys, host details, and raw operational logs out of public files.
- Follow GitHub’s [repository creation guide](https://docs.github.com/en/repositories/creating-and-managing-repositories/creating-a-new-repository) when you are ready to publish your own repository.
- Ask someone to follow your README in a clean lab. Fix any step they cannot reproduce.

## 4. Write a résumé bullet from your evidence

Use an action, the project scope, and a verified result. Identify it as a personal lab project if that is where you ran it.

> Built and tested a Bash backup and recovery lab on Ubuntu, verified restored files against a synthetic fixture, and documented a checksum failure and its exit status.

Use this wording only if it describes what you actually ran. Substitute your own result and link to the project README.
