# Build your own Bash lab

Start with one Ubuntu 24.04 LTS virtual machine. It covers the chapter labs and the capstone checks. You can run the baseline labs on your computer without a paid cloud account.

## 1. Choose and install your environment

1. **Choose a VM application that supports your host.** On Intel or AMD hardware, use an Ubuntu installer for `amd64`. On Apple silicon or another ARM64 host, use an `arm64` installer. See the [Ubuntu downloads](https://ubuntu.com/download/server) and [Arm downloads](https://ubuntu.com/download/server/arm).
2. **Create a VM named `bash-lab`.** Start with 2 virtual CPUs, 4 GB of RAM, and a 30 GB virtual disk. Use NAT for package downloads and leave inbound port forwarding disabled for the baseline.
3. **Attach the ISO and install Ubuntu onto the VM’s virtual disk.** Create a regular account, such as `student`, with access to `sudo`. Follow the [Ubuntu Server installer guide](https://ubuntu.com/server/docs/tutorial/basic-installation/) if your VM application needs you to select the installer image manually.
4. **Log into the VM.** Verify that the next commands are running inside Ubuntu.

   ```bash
   cat /etc/os-release
   uname -m
   bash --version
   id -un
   ```

   Look for Ubuntu 24.04, Bash 5.2 or later, and your regular username. Run application and test commands as that regular user.

**Windows option:** WSL 2 can run the basic shell exercises. Follow [Install WSL](https://learn.microsoft.com/windows/wsl/install), run `wsl --list --online` in PowerShell, and install Ubuntu 24.04 using the name shown by WSL. Use a VM for exercises that rely on an independent Linux host, service behavior, or VM networking.

## 2. Install the tools and run a lab

1. In the Ubuntu terminal, install the core tools.

   ```bash
   sudo apt update
   sudo apt install git python3 jq curl shellcheck bats gawk file rsync openssh-client iproute2 procps psmisc ca-certificates
   ```

2. Keep the companion checkout in your home directory.

   ```bash
   cd "$HOME"
   git clone https://github.com/VERIQTA-PRESS-BOOKS/bash-in-practice.git
   cd bash-in-practice
   bash scripts/check-environment.sh
   ```

3. Run your first chapter lab, then verify it in a temporary copy.

   ```bash
   (cd chapters/chapter-01 && bash lab.sh)
   bash scripts/verify-labs.sh chapter 1
   ```

   The first command prints your Bash version, working directory, and `printf` information. The verifier should print `PASS chapter-01`.

4. Shut down the VM and take a snapshot named `bash-lab-clean` if your VM application supports snapshots. Start the VM again when you are ready to work. Use a snapshot or a fresh checkout to repeat a stateful exercise.

## 3. Prepare for networking and deployment exercises

- **Chapter 18 · HTTP:** Use the supplied loopback fixture on port `8080`. Start it in a second Ubuntu terminal at the repository root, and stop it with Ctrl+C after the manual exercise. The focused verifier starts and stops its own fixture.

  ```bash
  python3 chapters/chapter-18/fixtures/api-server.py
  ```

- **Chapter 19 · Kubernetes:** Run the chapter’s local syntax and help checks first. Use the book’s disposable cluster for rollout and rollback exercises. Before any write, verify the active context with `kubectl config current-context` and confirm that it points to the lab.

If a loopback port is already in use, run `ss -ltn` inside Ubuntu and stop the previous fixture from its original terminal. Use the [root README](../) to choose the next lab and the [portfolio guide](portfolio.md) to document what you build.
