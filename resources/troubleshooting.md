# Troubleshoot a lab

| What you observe | What to check |
| --- | --- |
| Bash feature or utility option is missing | Run `bash --version` and `cat /etc/os-release`. Start the Ubuntu lab if you are in the host shell. |
| A file or fixture cannot be opened | Run `pwd` and `ls`. Follow the lab’s setup block before its check block. |
| A JSON command prints diagnostics | Keep stdout and stderr in separate files and record the command's exit status immediately. |
| A fixture cannot bind to a port | Stop the previous fixture from its own terminal. Use `ss -ltn` to check whether the lab port is occupied. |
| An example reports an unhealthy result | Read the expected result in the README. Failure exercises often return an intentional nonzero status. |
| A test sees output from a previous run | Repeat the exercise in a clean checkout or follow the lab’s cleanup instructions. |

Collect evidence locally:

```bash
bash lab.sh > output.txt 2> diagnostics.txt
status=$?
printf 'exit=%s\n' "$status"
```

Run the command from the directory of the chapter you are working on. If you report a problem, include the book section, command, expected result, actual result, Bash version, and operating system. Remove credentials, hostnames, and other private data as needed.
