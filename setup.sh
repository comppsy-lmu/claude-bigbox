#!/usr/bin/env bash
# setup.sh — one-time interactive setup for GPU server access from this laptop.
# Run as your normal user (NOT sudo):   bash setup.sh
# Server addresses and settings come from servers.conf next to this script.
# Safe to re-run: it overwrites its own config file and reuses an existing key.
set -euo pipefail

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }
ask()  { local v; read -r -p "  $1 [${2:-}]: " v; v="${v:-${2:-}}"; v="${v#"${v%%[![:space:]]*}"}"; printf '%s' "${v%"${v##*[![:space:]]}"}"; }
# addresses and usernames: letters, digits, . - _ : @ only (no spaces, no config syntax)
valid() { [[ -z $2 || $2 =~ ^[A-Za-z0-9._:@-]+$ ]] || die "Invalid $1: '$2'. Use letters, digits and . - _ : only."; }
confirm() { local v; read -r -p "  $1 [${2:-y}/n]: " v; v="${v:-${2:-y}}"; [[ $v =~ ^[Yy] ]]; }

[[ $EUID -eq 0 ]] && die "Don't run this with sudo. Run it as your normal user: bash setup.sh"
command -v ssh >/dev/null || die "ssh not found. Install OpenSSH first."

SSH_DIR="$HOME/.ssh"; CONF_DIR="$SSH_DIR/config.d"; KEY="$SSH_DIR/id_ed25519"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$CONF_DIR"; chmod 700 "$SSH_DIR"

# ---------------------------------------------------------------- settings
CONF_FILE="$SCRIPT_DIR/servers.conf"
[[ -f $CONF_FILE ]] || die "servers.conf not found next to setup.sh."
JUMP_ADDR=""; GPU_ADDR=""; TORCH_CUDA="cu124"; CACHE_DIR='$HOME/.cache'; DATA_DIR='$HOME/data'; THREADS=8
# shellcheck disable=SC1090
source "$CONF_FILE"
[[ $JUMP_ADDR == JUMP_HOST_ADDRESS || $GPU_ADDR == GPU_SERVER_ADDRESS || -z $GPU_ADDR ]] \
  && die "Fill in the addresses in servers.conf first."
valid "JUMP_ADDR in servers.conf" "$JUMP_ADDR"; valid "GPU_ADDR in servers.conf" "$GPU_ADDR"
[[ $TORCH_CUDA =~ ^cu[0-9]+$ ]] || die "TORCH_CUDA in servers.conf should look like cu124."
[[ $THREADS =~ ^[0-9]+$ ]] || die "THREADS in servers.conf should be a number."

say "Your details (press Enter to accept the value in brackets)"
[[ -n $JUMP_ADDR ]] && echo "  Jump host:  $JUMP_ADDR"
echo "  GPU server: $GPU_ADDR"
JUMP_USER=""
[[ -n $JUMP_ADDR ]] && JUMP_USER=$(ask "Your username on the jump host" "$USER")
GPU_USER=$(ask "Your username on the GPU server" "${JUMP_USER:-$USER}")
LABEL=$(ask "Label for this laptop's key" "$USER@$(hostname -s 2>/dev/null || hostname)")
valid "jump host username" "$JUMP_USER"; valid "GPU server username" "$GPU_USER"
valid "key label" "$LABEL"

# ---------------------------------------------------------------- ssh config
say "Writing SSH config"
CONF="$CONF_DIR/gpubox"
{
  echo "# written by setup.sh — re-run the script to change"
  if [[ -n $JUMP_ADDR ]]; then
    cat <<EOF
Host jumphost
  HostName $JUMP_ADDR
  User $JUMP_USER
  ControlMaster auto
  ControlPath ~/.ssh/cm-%C
  ControlPersist 30m

EOF
  fi
  cat <<EOF
Host gpubox
  HostName $GPU_ADDR
  User $GPU_USER
EOF
  [[ -n $JUMP_ADDR ]] && echo "  ProxyJump jumphost"
  cat <<EOF
  ControlMaster auto
  ControlPath ~/.ssh/cm-%C
  ControlPersist 30m
  ServerAliveInterval 30
  BatchMode yes
EOF
} > "$CONF"
chmod 700 "$CONF_DIR"; chmod 600 "$CONF"
ok "Wrote $CONF"

# Include must be at the very top of ~/.ssh/config
touch "$SSH_DIR/config"; chmod 600 "$SSH_DIR/config"
if ! grep -qE '^\s*Include\s+~/.ssh/config.d/\*' "$SSH_DIR/config"; then
  cp -p "$SSH_DIR/config" "$SSH_DIR/config.bak.$(date +%Y%m%d%H%M%S)"
  { echo "Include ~/.ssh/config.d/*"; echo; cat "$SSH_DIR/config"; } > "$SSH_DIR/config.tmp"
  mv "$SSH_DIR/config.tmp" "$SSH_DIR/config"
  ok "Added Include line to ~/.ssh/config (backup saved next to it)"
fi
chmod 600 "$SSH_DIR/config"

# ---------------------------------------------------------------- key
say "SSH key"
HAS_PASS=no
if [[ -f $KEY ]]; then
  ok "Reusing existing key $KEY"
  ssh-keygen -y -P "" -f "$KEY" >/dev/null 2>&1 || HAS_PASS=yes
else
  echo "  A passphrase is optional. Without one there's nothing to unlock, ever;"
  echo "  that's fine if your disk is encrypted (FileVault/BitLocker/LUKS)."
  if confirm "Protect the key with a passphrase?" n; then
    ssh-keygen -t ed25519 -C "$LABEL" -f "$KEY"; HAS_PASS=yes
  else
    ssh-keygen -t ed25519 -C "$LABEL" -f "$KEY" -N "" -q
  fi
  ok "Created $KEY"
fi

if [[ $HAS_PASS == yes ]]; then
  if [[ $(uname) == Darwin ]]; then
    install -m 600 /dev/null "$CONF_DIR/00-keychain"
    cat > "$CONF_DIR/00-keychain" <<EOF
Host *
  AddKeysToAgent yes
  UseKeychain yes
EOF
    ssh-add --apple-use-keychain "$KEY"
    ok "Key stored in macOS Keychain (survives reboots)"
  elif ssh-add -l >/dev/null 2>&1 || [[ $? -eq 1 ]]; then
    ssh-add "$KEY"
    ok "Key loaded into your ssh-agent"
    warn "If it's gone after a reboot, your desktop keyring isn't acting as the agent."
  else
    warn "No ssh-agent running. Start one or use a password manager's SSH agent."
  fi
fi

# ---------------------------------------------------------------- install key
copy_key() {  # $1 = host alias
  if ssh -o BatchMode=yes -o ConnectTimeout=10 "$1" true 2>/dev/null; then
    ok "$1: key already works"; return
  fi
  echo "  Installing key on $1 — enter your password (and 2FA, if asked):"
  if command -v ssh-copy-id >/dev/null; then
    ssh-copy-id -i "$KEY.pub" -o BatchMode=no "$1" \
      || die "Couldn't install the key on $1. Check the address and username, then re-run."
  else
    ssh -o BatchMode=no "$1" 'umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys' < "$KEY.pub" \
      || die "Couldn't install the key on $1. Check the address and username, then re-run."
  fi
  ok "$1: key installed"
}

say "Installing your key on the server(s)"
[[ -n $JUMP_ADDR ]] && copy_key jumphost
copy_key gpubox

# ---------------------------------------------------------------- verify
say "Checking the connection"
if ssh -o ConnectTimeout=15 gpubox true 2>/dev/null; then
  ok "Connected silently — Claude can use the server."
else
  warn "Silent login failed. If the jump host uses 2FA, open the connection manually:"
  echo "      ssh -o BatchMode=no -fN gpubox"
  echo "  Run that whenever the connection has been idle for 30+ minutes, then start Claude."
  if confirm "Try that now?" y; then
    ssh -o BatchMode=no -fN gpubox && ssh gpubox true && ok "Connected."
  fi
fi

# ---------------------------------------------------------------- bootstrap
if [[ -f $SCRIPT_DIR/bootstrap.sh ]] && ssh gpubox true 2>/dev/null; then
  if ssh gpubox 'test -f ~/.agentrc' 2>/dev/null; then
    ok "Server already bootstrapped for $GPU_USER"
  elif confirm "Server not set up for your account yet. Run bootstrap.sh now? (takes a few minutes)" y; then
    scp -q "$SCRIPT_DIR/bootstrap.sh" gpubox:~/
    ssh gpubox "TORCH_CUDA=$TORCH_CUDA THREADS=$THREADS CACHE_DIR=$(printf %q "$CACHE_DIR") DATA_DIR=$(printf %q "$DATA_DIR") bash ~/bootstrap.sh"
  fi
fi

say "Done. Start Claude Code in the project folder."
