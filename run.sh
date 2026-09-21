#!/usr/bin/env bash
# run.sh — LOCAL. Sync code to the server and start a job in tmux.
# Usage: ./run.sh <jobname> <script.py> [args...]
set -euo pipefail
JOB="${1:?usage: ./run.sh <jobname> <script.py> [args...]}"
SCRIPT="${2:?usage: ./run.sh <jobname> <script.py> [args...]}"
shift 2
ARGS="$(printf ' %q' "$@")"

ssh gpubox true 2>/dev/null || { echo "Can't reach gpubox. Run: ssh -o BatchMode=no -fN gpubox"; exit 1; }
ssh gpubox "tmux has-session -t '$JOB' 2>/dev/null" && { echo "Job '$JOB' is already running. Pick another name or stop it first."; exit 1; }

rsync -az --exclude .git --exclude .venv --exclude outputs/ ./ gpubox:~/work/
ssh gpubox "source ~/.agentrc && cd ~/work && \
  tmux new-session -d -s '$JOB' 'nice -n 10 .venv/bin/python $SCRIPT$ARGS 2>&1 | tee ~/logs/$JOB.log'"

echo "launched $JOB"
echo "  progress: ssh gpubox 'tail -n 30 ~/logs/$JOB.log'"
echo "  running?: ssh gpubox 'tmux has-session -t $JOB 2>/dev/null && echo RUNNING || echo DONE'"
