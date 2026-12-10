# Set up the lab

Run the exercises as a regular user in an Ubuntu 24.04 LTS VM. Use an isolated lab for tests that create archives, start local services, or modify a deployment. Projects with optional live SSH, Kubernetes, or external endpoints have their own prerequisites in the book.

Install the core tools from the Ubuntu terminal:

```bash
sudo apt update
sudo apt install git python3 jq curl shellcheck bats gawk file rsync openssh-client iproute2 procps psmisc ca-certificates
```

Then clone and verify your setup:

```bash
git clone https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice.git
cd bash-in-practice
bash scripts/check-environment.sh
```

Open [Chapter 1](../chapters/chapter-01/) or pick the [project](../projects/) you are reading. Use a separate VM or clean checkout if you want to repeat a stateful exercise from the beginning.

[Ubuntu downloads](https://ubuntu.com/download)

From the repository root, run `bash scripts/verify-labs.sh project 7` to check one project or `bash scripts/verify-labs.sh all` to check the whole companion. Use the [root README](../) for more commands and port requirements.
