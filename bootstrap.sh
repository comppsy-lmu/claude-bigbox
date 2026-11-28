#!/usr/bin/env bash
# bootstrap.sh: set up an account on bigbox. No sudo needed, safe to re-run.
# setup.sh runs it and passes the settings from servers.conf.
set -euo pipefail

# Installing these needs root, so only the admin can fix them.
need=()
for tool in tmux rsync curl; do command -v "$tool" >/dev/null || need+=("$tool"); done
command -v nvidia-smi >/dev/null || need+=("the NVIDIA driver (nvidia-smi)")
if [ ${#need[@]} -gt 0 ]; then
  echo "Missing on bigbox; ask the admin to install:" >&2
  printf '  - %s\n' "${need[@]}" >&2
  exit 1
fi

CACHE_DIR="$SCRATCH_DIR/cache"
DATA_DIR="$SCRATCH_DIR/data"
install -d -m 700 "$SCRATCH_DIR"
mkdir -p "$SCRATCH_DIR/work" "$DATA_DIR" "$CACHE_DIR/tmp" "$HOME/logs" "$HOME/.local/bin"
# bigbox-run uses ~/work. Keeping it on the same volume as the uv cache lets uv
# hard-link packages, so each project's venv costs almost no space.
[ -e "$HOME/work" ] || ln -s "$SCRATCH_DIR/work" "$HOME/work"

# uv installs into ~/.local/bin
if [ ! -x "$HOME/.local/bin/uv" ]; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
fi
export PATH="$HOME/.local/bin:$PATH"

# micromamba installs non-Python tools from conda-forge
if [ ! -x "$HOME/.local/bin/micromamba" ]; then
  case "$(uname -m)" in aarch64) MM=linux-aarch64 ;; *) MM=linux-64 ;; esac
  curl -fsSLo "$HOME/.local/bin/micromamba" \
    "https://github.com/mamba-org/micromamba-releases/releases/latest/download/micromamba-$MM"
  chmod +x "$HOME/.local/bin/micromamba"
fi

# Sourced by every remote command
cat > "$HOME/.agentrc" <<EOF
export PATH="\$HOME/.local/bin:\$PATH"
export HF_HOME="$CACHE_DIR/hf"
export TORCH_HOME="$CACHE_DIR/torch"
export UV_CACHE_DIR="$CACHE_DIR/uv"
export TMPDIR="$CACHE_DIR/tmp"
export DATA_DIR="$DATA_DIR"
export MAMBA_ROOT_PREFIX="$CACHE_DIR/mamba"
# uv picks the matching CUDA build whenever torch is installed
export UV_TORCH_BACKEND="$TORCH_CUDA"
# conda-forge tools come last, so the system's own versions win
export PATH="\$PATH:$CACHE_DIR/mamba/envs/tools/bin"
EOF
source "$HOME/.agentrc"
[ -d "$MAMBA_ROOT_PREFIX/envs/tools" ] || micromamba create -y -n tools

# R ignores a personal library that doesn't exist yet, and install.packages()
# then fails in scripts.
if command -v Rscript >/dev/null; then
  mkdir -p "$(Rscript -e 'cat(Sys.getenv("R_LIBS_USER"))')"
fi

# Check the GPUs in a throwaway environment. This also fills uv's cache, so the
# per-project environments bigbox-run creates install torch in seconds.
CHECK="$CACHE_DIR/tmp/gpu-check"
rm -rf "$CHECK"
uv venv -q --python 3.11 "$CHECK"
echo "Installing torch to check the GPUs (about 3 GB the first time, a few minutes)..."
uv pip install --python "$CHECK/bin/python" torch numpy

"$CHECK/bin/python" - <<'PY'
import torch
print("torch", torch.__version__, "| cuda", torch.version.cuda,
      "| available", torch.cuda.is_available())
for i in range(torch.cuda.device_count()):
    print(f"GPU {i}:", torch.cuda.get_device_name(i))
PY
rm -rf "$CHECK"
