# bigbox

What the server needs before colleagues run setup. All of it needs root; colleagues'
accounts don't get sudo.

## Packages

```bash
sudo apt install tmux rsync curl python3
```

Install the NVIDIA driver as well, and R (`r-base`) if people run R scripts.
`bootstrap.sh` stops and names anything that's missing.

## Logins

Setup installs each laptop's key using the person's bigbox password, so SSH password
logins must be allowed (`PasswordAuthentication yes`, Debian's default).

## Storage

Each person gets their own folder inside `SCRATCH_DIR` (set in `servers.conf`). The
parent folder has to let everyone create one, and it should be on the largest disk:

```bash
sudo mkdir -p /scratch && sudo chmod 1777 /scratch
```

As in `/tmp`, everyone can create a folder there but not touch anyone else's.
`bootstrap.sh` makes each person's folder private.

## When RAM runs out

earlyoom ends a process when RAM and swap run low, before the box grinds to a halt. It
ends the process with the highest `oom_score`, and `bigbox-run` raises that score for
every job, so jobs go first. A small script logs each kill, and `bigbox-status` shows
them under "Ended when RAM ran out".

```bash
sudo apt install earlyoom
```

Put this in `/etc/default/earlyoom`. Add the process names of anything that must never be
ended, such as `ollama` or `rserver`, to `--avoid`:

```
EARLYOOM_ARGS="-r 3600 -m 5 -s 50 --avoid ^(sshd|sshd-session|systemd|systemd-journal|dockerd|containerd|containerd-shim)$ -N /usr/local/bin/earlyoom-note"
```

With these settings, earlyoom acts once less than 5% of RAM is free and more than half
of the swap is used.

`/usr/local/bin/earlyoom-note`, made executable with `sudo chmod 755`:

```sh
#!/bin/sh
# earlyoom runs this after ending a process; bigbox-status shows the last entries.
# The process name is chosen by its owner, so keep only safe characters.
name=$(printf '%s' "$EARLYOOM_NAME" | tr -cd 'A-Za-z0-9._-' | cut -c1-16)
user=$(getent passwd "$EARLYOOM_UID" | cut -d: -f1)
echo "$(date '+%F %T') ${user:-uid $EARLYOOM_UID} ${name:-?} (pid $EARLYOOM_PID)" >> /var/log/bigbox-oom.log
```

`/etc/systemd/system/earlyoom.service.d/bigbox.conf`, which lets the script write its
log:

```ini
[Service]
DynamicUser=no
ReadWritePaths=/var/log/bigbox-oom.log
```

The log file has to exist before earlyoom starts:

```bash
sudo install -m 644 /dev/null /var/log/bigbox-oom.log
sudo systemctl daemon-reload && sudo systemctl restart earlyoom
```

Services that others rely on, such as notebooks and model servers, should be ended
last. For a systemd service, add a drop-in such as
`/etc/systemd/system/jupyterhub.service.d/oom.conf`, then run
`sudo systemctl daemon-reload` and restart the service:

```ini
[Service]
OOMScoreAdjust=-900
```

For a Docker Compose service, add `oom_score_adj: -900` to it and run
`docker compose up -d`.
