# Remote GPU access for Claude Code

Claude runs on your laptop and uses the GPU server over SSH for compute. No root needed.

## Files

| File | What it is |
| --- | --- |
| `servers.conf` | Server addresses and shared settings. Filled in once for everyone. |
| `setup.sh` | Interactive setup for your laptop. |
| `bootstrap.sh` | Sets up your account on the server. Run by `setup.sh`. |
| `run.sh` | Syncs code and launches a job. |
| `CLAUDE.md` | Rules Claude follows. |

## Setup (once per laptop)

```bash
bash setup.sh        # as your normal user — not sudo
```

It reads the addresses from `servers.conf`, asks for your usernames, then creates a key for this laptop, writes your SSH config, installs the key on both hosts (you'll type your password once per host), checks the connection, and sets up your account on the server if it isn't already.

Re-running is safe; do it if `servers.conf` changes. To revoke a lost laptop, delete its line from `~/.ssh/authorized_keys` on both hosts.

**If the jump host uses 2FA:** before starting Claude Code, run this whenever the connection has been idle for 30+ minutes, and approve once:

```bash
ssh -o BatchMode=no -fN gpubox
```

## Use it

```bash
./run.sh myjob train.py --lr 3e-4               # sync code + launch in tmux
ssh gpubox 'tail -n 30 ~/logs/myjob.log'        # check progress
rsync -az gpubox:~/work/outputs/ ./outputs/     # pull results
```

The rules Claude follows are in `CLAUDE.md`.

## Etiquette — the box is shared

- Check `nvidia-smi` and `uptime` before launching.
- Pin a GPU with `CUDA_VISIBLE_DEVICES` instead of assuming device 0.
- Use unique tmux job names (`tmux ls` first).
- Kill your crashed jobs so they don't hold VRAM.
