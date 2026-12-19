# Build on a chapter lab for your portfolio

Choose one lab you can explain and reproduce. An interviewer should be able to see what problem you worked on, what you changed, and what evidence you collected.

## 1. Start with a verified baseline

1. Pick a [chapter lab](../chapters/) or the [Chapter 20 capstone](../capstone/) as the starting point.
2. Run the baseline in your [own lab](setup.md). From the companion root, run the check for your chosen lab. For example, use `chapter 4` for Chapter 4 or `capstone` for the Chapter 20 toolkit.

   ```bash
   bash scripts/verify-labs.sh chapter 4
   bash scripts/verify-labs.sh capstone
   ```

3. Record your environment, the command you ran, and the observed result. Keep a short sample of output that contains only fixture or synthetic data.

## 2. Build an extension you can explain

1. Create a separate workspace for your own implementation.

   ```bash
   mkdir -p "$HOME/bash-portfolio/server-reporting-lab"
   cd "$HOME/bash-portfolio/server-reporting-lab"
   git init -b main
   ```

2. Choose one change with a measurable result. For example, extend a server report to distinguish warnings from incomplete measurements.
3. Add a reproducible check for the change. Record one successful case and one controlled failure. Keep the exact commands and their exit statuses.
4. Credit *Bash in Practice* and link to the original companion. Publish your independently written implementation and write-up. Link to the exercise and keep the supplied companion files out of your portfolio repository.

## 3. Prepare your lab for GitHub

- Start with the [portfolio README template](portfolio-readme-template.md).
- Include your lab prerequisites, runnable commands, expected results, and how you verified your change.
- Use synthetic data. Review `git status --short` before committing and leave credentials, private keys, host details, and raw operational logs out of public files.
- Follow GitHub’s [repository creation guide](https://docs.github.com/en/repositories/creating-and-managing-repositories/creating-a-new-repository) when you are ready to publish your own repository.
- Ask someone to follow your README in a clean lab. Fix any step they cannot reproduce.

## 4. Write a résumé bullet from your evidence

Use an action, the scope of your lab, and a verified result. Identify it as a personal lab if that is where you ran it.

> Extended a Bash server report in an Ubuntu lab, verified warning and incomplete results with synthetic inputs, and documented the test commands and exit statuses.

Use this wording only if it describes what you actually ran. Substitute your own result and link to your README.
