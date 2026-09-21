#!/usr/bin/env bash
# bootstrap.sh — runs ON THE GPU SERVER, once per account. No sudo. Safe to re-run.
# Normally started by setup.sh, which passes the settings from servers.conf.
set -euo pipefail

expand() { local v="${1//\$USER/$USER}"; v="${v//\$HOME/$HOME}"; printf '%s' "${v/#\~/$HOME}"; }
TORCH_CUDA="${TORCH_CUDA:-cu124}"
CACHE="$(expand "${CACHE_DIR:-\$HOME/.cache}")"
DATA="$(expand "${DATA_DIR:-\$HOME/data}")"
THREADS="${THREADS:-8}"
WORK="$HOME/work"

mkdir -p "$WORK" "$DATA" "$HOME/logs" "$HOME/.local/bin" "$CACHE"/{hf,torch,pip,uv,tmp}

# uv: self-contained, installs into ~/.local/bin
if ! command -v uv >/dev/null && [ ! -x "$HOME/.local/bin/uv" ]; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
fi
export PATH="$HOME/.local/bin:$PATH"

# Environment every remote command sources
cat > "$HOME/.agentrc" <<EOF
export PATH="\$HOME/.local/bin:\$PATH"
export HF_HOME="$CACHE/hf"
export TORCH_HOME="$CACHE/torch"
export PIP_CACHE_DIR="$CACHE/pip"
export UV_CACHE_DIR="$CACHE/uv"
export TMPDIR="$CACHE/tmp"
export DATA_DIR="$DATA"
export OMP_NUM_THREADS=$THREADS MKL_NUM_THREADS=$THREADS
export OPENBLAS_NUM_THREADS=$THREADS NUMEXPR_NUM_THREADS=$THREADS
EOF
# shellcheck disable=SC1091
source "$HOME/.agentrc"

cd "$WORK"
[ -d .venv ] || uv venv --python 3.11
uv pip install --python "$WORK/.venv/bin/python" torch \
  --index-url "https://download.pytorch.org/whl/$TORCH_CUDA"

"$WORK/.venv/bin/python" - <<'PY'
import torch
print("torch", torch.__version__, "| cuda", torch.version.cuda,
      "| available", torch.cuda.is_available())
if torch.cuda.is_available():
    print("device:", torch.cuda.get_device_name(0))
PY
