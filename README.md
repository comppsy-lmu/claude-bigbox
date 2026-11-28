# bigbox

A Claude Code plugin for running heavy jobs (CPU, RAM, GPU) on bigbox, the shared
server. Claude stays on your laptop and talks to bigbox over SSH.

## What you need from the admin

- the jump host address and password
- bigbox's address and SSH port
- your username and password on bigbox
- the fingerprints of both servers, to check against what setup shows you

## Install

In a terminal (this also works if you use Claude Code inside VS Code):

```bash
claude plugin marketplace add comppsy-lmu/claude-bigbox
claude plugin install bigbox@claude-bigbox
```

Then start a new Claude Code session, type `/bigbox:setup` and run the command it gives
you in a terminal. Setup asks for the details above and installs an SSH key for this
laptop. You type each password once. Running it again is safe.

If you lose a laptop, tell the admin so they can remove its key.

## Use

From any project, ask Claude to run something on bigbox, for example "fit this model
on bigbox". Claude copies the project to `~/work/<project>/` there, starts the script
with `bigbox-run` and fetches the results from `outputs/`. Before starting, it checks
with `bigbox-status` who is using the GPUs, CPU and RAM, and when something fails it
tells you whether it's your code, a busy box, or something for the admin.

Projects, caches and data live on `/scratch`, a 3.6 TB RAID volume. Each project gets
its own Python environment there, built from its `requirements.txt`. R has lme4, brms,
rstan, tidyverse and many more installed; other packages go into your own R library.

The box is shared, so stop jobs you no longer need; they hold on to memory and GPUs.
Claude asks before running more than three jobs of yours at once.

## Updates

```bash
claude plugin marketplace update claude-bigbox
claude plugin update bigbox@claude-bigbox
```

Then start a new Claude Code session.

## Maintenance

| Path | |
| --- | --- |
| `servers.conf` | Shared settings: jump account, torch CUDA build, scratch folder, job limit |
| `skills/server/SKILL.md` | Rules Claude follows on bigbox |
| `skills/setup/SKILL.md` | The `/bigbox:setup` command |
| `bin/bigbox-run` | Copies a project to bigbox and starts a job |
| `bin/bigbox-status` | Shows what is using bigbox's GPUs, CPU, RAM and disk |
| `lib/connection.sh` | Explains which connection step failed, for both commands |
| `setup.sh` | Laptop setup |
| `bootstrap.sh` | Sets up an account on bigbox; run by `setup.sh` |
| `jumphost/` | The shared jump host account |
| `.claude-plugin/marketplace.json` | Makes the repo installable |

New person: `sudo adduser <name>` on bigbox (no sudo rights), then send them the
details above. Get the fingerprints with `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`
on each server. Send passwords privately, not by email or in a group chat.

Removing a laptop: delete its line from `~/.ssh/authorized_keys` in the person's
bigbox account and from `/home/bigboxjump/.ssh/authorized_keys` on the jump host.
Lines end with the laptop's `user@hostname`.

Removing a person: `sudo usermod -e 1 <name>` on bigbox, or delete the account.
`usermod -L` only blocks the password, not SSH keys. To shut out everyone who knew
the jump password, see `jumphost/README.md`.

Every commit reaches everyone's laptop on their next update, including the
instructions Claude follows. Keep two-factor login on for everyone in the GitHub
organisation, and don't rename or delete the repo; someone else could take over the name.

Don't set a `version` in `marketplace.json`. Without one, every commit is a new
version.
