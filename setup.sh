#!/usr/bin/env bash
# setup.sh: connect this laptop to bigbox. Run in a terminal as your normal user.
# Shared settings come from servers.conf; addresses, ports and usernames are asked for.
# Safe to re-run.
set -euo pipefail

say()  { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }
ask()  { local v; read -r -p "  $1 [${2:-}]: " v; v="${v:-${2:-}}"; v="${v#"${v%%[![:space:]]*}"}"; printf '%s' "${v%"${v##*[![:space:]]}"}"; }
# Values go into the SSH config, so only allow characters that are safe there.
valid() { [[ -z $2 || $2 =~ ^[A-Za-z0-9._:@-]+$ ]] || die "Invalid $1: '$2'. Use letters, digits and . - _ : @ only."; }
confirm() { local v d=${2:-y}; read -r -p "  $1 [$([[ $d == y ]] && echo Y/n || echo y/N)]: " v; v="${v:-$d}"; [[ $v =~ ^[Yy] ]]; }

[[ $EUID -eq 0 ]] && die "Don't run this with sudo. Run it as your normal user: bash setup.sh"
command -v ssh >/dev/null || die "ssh not found. Install OpenSSH first."

# $USER isn't set everywhere (docker exec, some minimal shells).
ME="${USER:-$(id -un)}"
SSH_DIR="$HOME/.ssh"; CONF_DIR="$SSH_DIR/config.d"; KEY="$SSH_DIR/id_ed25519"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$CONF_DIR"; chmod 700 "$SSH_DIR"

CONF_FILE="$SCRIPT_DIR/servers.conf"
[[ -f $CONF_FILE ]] || die "servers.conf not found next to setup.sh."
source "$CONF_FILE"

say "Your details (press Enter to accept the value in brackets)"
JUMP_ADDR=$(ask "Jump host address (leave empty if you reach bigbox directly)" "")
JUMP_PORT=22
if [[ -n $JUMP_ADDR ]]; then
  JUMP_PORT=$(ask "Jump host SSH port" "22")
  JUMP_USER=$(ask "Username on the jump host" "${JUMP_USER:-$ME}")
fi
BOX_ADDR=$(ask "bigbox address" "")
[[ -n $BOX_ADDR ]] || die "The bigbox address is required."
BOX_PORT=$(ask "bigbox SSH port" "22")
BOX_USER=$(ask "Your username on bigbox" "$ME")
valid "jump host address" "$JUMP_ADDR"; valid "bigbox address" "$BOX_ADDR"
[[ $JUMP_PORT =~ ^[0-9]+$ && $BOX_PORT =~ ^[0-9]+$ ]] || die "SSH ports should be numbers."
valid "jump host username" "$JUMP_USER"; valid "bigbox username" "$BOX_USER"

say "Writing SSH config"
CONF="$CONF_DIR/bigbox"
{
  echo "# Written by setup.sh. Re-run it to change this file."
  if [[ -n $JUMP_ADDR ]]; then
    cat <<EOF
Host bigbox-jump
  HostName $JUMP_ADDR
  Port $JUMP_PORT
  User $JUMP_USER

EOF
  fi
  cat <<EOF
Host bigbox
  HostName $BOX_ADDR
  Port $BOX_PORT
  User $BOX_USER
EOF
  [[ -n $JUMP_ADDR ]] && echo "  ProxyJump bigbox-jump"
  cat <<EOF

Host bigbox bigbox-jump
  StrictHostKeyChecking ask
  ForwardAgent no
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

say "SSH key"
HAS_PASS=no
if [[ -f $KEY ]]; then
  ok "Reusing existing key $KEY"
  ssh-keygen -y -P "" -f "$KEY" >/dev/null 2>&1 || HAS_PASS=yes
else
  LABEL="$ME@$(hostname -s 2>/dev/null || hostname)"
  echo "  A passphrase is optional. Skipping it is fine if your disk is encrypted."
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
Host bigbox bigbox-jump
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

say "Installing the key"
if [[ -n $JUMP_ADDR ]]; then
  if ssh -o BatchMode=yes -o ConnectTimeout=10 bigbox-jump true 2>/dev/null; then
    ok "jump host: key already works"
  else
    # The jump account has no shell for ssh-copy-id; jumphost/bigbox-jump takes the key on stdin.
    echo "  Registering the key on the jump host. Enter the jump host password (nothing shows while you type):"
    ssh -o BatchMode=no bigbox-jump enroll < "$KEY.pub" \
      || die "Couldn't register the key on the jump host. Check its address, port, username and password, then re-run."
    ok "jump host: key registered"
  fi
fi
if ssh -o BatchMode=yes -o ConnectTimeout=10 bigbox true 2>/dev/null; then
  ok "bigbox: key already works"
else
  echo "  Installing the key on bigbox. Enter your bigbox password (nothing shows while you type):"
  ssh-copy-id -i "$KEY.pub" -o BatchMode=no bigbox \
    || die "Couldn't install the key on bigbox. Check the address, username and password, then re-run."
  ok "bigbox: key installed"
fi

say "Checking the connection"
ssh -o ConnectTimeout=15 bigbox true 2>/dev/null \
  || die "Logging in to bigbox with the key failed. Re-run setup; if that doesn't help, ask the admin."
ok "Connected."

if ssh bigbox 'test -f ~/.agentrc'; then
  ok "Your account on bigbox is already set up"
elif confirm "Set up your bigbox account now? Takes a few minutes." y; then
  scp -q "$SCRIPT_DIR/bootstrap.sh" bigbox:~/
  # $USER in SCRATCH_DIR is expanded on bigbox, not here.
  ssh bigbox "TORCH_CUDA=$TORCH_CUDA SCRATCH_DIR=$SCRATCH_DIR bash ~/bootstrap.sh"
fi

say "Done. Claude can now use bigbox from any project."
