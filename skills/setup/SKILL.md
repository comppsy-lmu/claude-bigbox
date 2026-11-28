---
name: setup
description: Set up this laptop for bigbox, the shared compute server, or repair one that can no longer log in. Needed once per laptop.
---

Setup asks for passwords, so it can't run in your Bash tool. Give the user this command
for a terminal, exactly as written:

    bash "${CLAUDE_PLUGIN_ROOT}/setup.sh"

Many users have never used a terminal. Briefly tell them:

- Open a terminal (the Terminal app on a Mac, the Ubuntu app under WSL on Windows),
  paste the command and press Enter.
- A value in brackets, like `[22]`, is the default; press Enter to keep it.
- For `[Y/n]` or `[y/N]`, type `y` or `n` and press Enter. The capital letter is what
  Enter alone picks.
- Passwords don't show while typing, not even as dots. Type it and press Enter.
- The first connection to each server asks `Are you sure you want to continue
  connecting` and shows a fingerprint (`SHA256:...`). Type `yes` only if it matches the
  fingerprint the admin sent for that server; otherwise type `no` and tell the admin.
- If something fails, the message says what to check. Running the command again is safe.

When they're done, check with `ssh bigbox true`.
