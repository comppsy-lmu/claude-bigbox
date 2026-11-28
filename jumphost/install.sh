#!/usr/bin/env bash
# install.sh: set up the shared bigboxjump account on the jump host. Run from your laptop.
# Safe to re-run: it updates the login command and the sshd block, and keeps keys and password.
set -euo pipefail
USAGE="usage: bash jumphost/install.sh root@<jump-host> <bigbox-address>:<port>"
HOST="${1:?$USAGE}"
TARGET="${2:?$USAGE}"
[[ $TARGET =~ ^[A-Za-z0-9._-]+:[0-9]+$ ]] || { echo "The second argument should be bigbox's address and SSH port, like 10.0.0.5:22"; exit 1; }
cd "$(dirname "$0")"

scp -p bigbox-jump "$HOST":/usr/local/bin/
ssh "$HOST" "TARGET=$TARGET bash -s" <<'REMOTE'
set -euo pipefail
LOGIN=/usr/local/bin/bigbox-jump
# The login command is also the shell, so the password opens nothing else.
if id bigboxjump >/dev/null 2>&1; then usermod -s "$LOGIN" bigboxjump
else useradd --create-home --shell "$LOGIN" bigboxjump; fi
install -d -m 700 -o bigboxjump -g bigboxjump /home/bigboxjump/.ssh
[ -f /home/bigboxjump/.ssh/authorized_keys ] \
  || install -m 600 -o bigboxjump -g bigboxjump /dev/null /home/bigboxjump/.ssh/authorized_keys

# Drop any earlier version of the block and append the current one at the very end:
# everything after a Match line belongs to it.
NEW=/etc/ssh/sshd_config.new
awk '/^Match User bigboxjump$/ {skip=1; next} skip && /^Match / {skip=0} !skip' /etc/ssh/sshd_config \
  | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' > "$NEW"
cat >> "$NEW" <<CONF

Match User bigboxjump
    PasswordAuthentication yes
    ExposeAuthInfo yes
    AllowTcpForwarding local
    PermitOpen $TARGET
    AllowStreamLocalForwarding no
    AllowAgentForwarding no
    X11Forwarding no
    PermitTTY no
    ForceCommand $LOGIN
CONF
chmod 644 "$NEW"
sshd -t -f "$NEW" || { rm -f "$NEW"; echo "sshd rejected the new config; nothing was changed." >&2; exit 1; }
cp -p /etc/ssh/sshd_config "/etc/ssh/sshd_config.bak.$(date +%Y%m%d%H%M%S)"
mv "$NEW" /etc/ssh/sshd_config
echo "Settings for bigboxjump:"
sshd -T -C user=bigboxjump,host=test,addr=1.2.3.4 \
  | grep -E '^(passwordauthentication|exposeauthinfo|allowtcpforwarding|permitopen|allowstreamlocalforwarding|allowagentforwarding|x11forwarding|permittty|permittunnel|forcecommand) ' \
  | sed 's/^/  /'
systemctl reload ssh
REMOTE

if ssh "$HOST" passwd -S bigboxjump | grep -q '^bigboxjump P '; then
  echo "The shared password is already set. To change it: ssh -t $HOST passwd bigboxjump"
else
  echo "Choose the shared password colleagues will type during setup:"
  ssh -t "$HOST" passwd bigboxjump
fi
echo "Done."
