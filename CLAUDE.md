## Remote GPU server (gpubox)

You run locally. The server `gpubox` is only for compute; reach it with `ssh gpubox '...'`.

- Every remote command: `ssh gpubox 'source ~/.agentrc && ...'`. There is no persistent
  shell — `cd` and `export` don't survive between calls. Forgetting the source is the
  most common failure (`uv: command not found`, caches filling the home quota).
- Launch jobs with `./run.sh <jobname> <script.py> [args]`. It syncs code and starts the
  job in tmux. Never run a long job inline; it will hit the tool timeout.
- Poll with `ssh gpubox 'tail -n 30 ~/logs/<jobname>.log'`. Pull results with
  `rsync -az gpubox:~/work/outputs/ ./outputs/`. Write job outputs to `outputs/`.
- Multi-line work goes in a local file, run via `run.sh` or rsynced and run by path.
  No long inline ssh strings.
- Datasets live on the server in `$DATA_DIR`. To inspect data, send a small script and
  return a short summary. Don't download large data.
- No sudo, ever. Python deps: `uv pip install --python ~/work/.venv/bin/python <pkg>`.
  Non-Python deps via micromamba. Only install torch builds matching `TORCH_CUDA` in
  `servers.conf`.
- The box is shared. Check `nvidia-smi` and `uptime` before launching. Pin a GPU with
  `CUDA_VISIBLE_DEVICES` instead of assuming device 0. Don't raise the thread limits
  set in `~/.agentrc`.
- Use job names unique to this machine; `ssh gpubox 'tmux ls'` first.
- If `ssh gpubox` fails with a permission or 2FA error, stop and ask the user to run
  `ssh -o BatchMode=no -fN gpubox`. Don't retry in a loop.
- Ask before `rm -rf`, `pkill`, `kill`, or anything destructive on the server.
