# Jump host account

Everyone reaches bigbox through `bigboxjump`, one shared account on the jump host. It
can't open a shell or copy files, and its password works nowhere else. It forwards
connections to bigbox's SSH port and accepts new laptop keys, but only from a login
with the shared password, which `setup.sh` does once per laptop.

## Setup

From a machine with root access to the jump host:

```bash
bash jumphost/install.sh root@<jump-host> <bigbox-address>:<port>
```

Use bigbox's address and SSH port as seen from the jump host. The script copies
`bigbox-jump`, the account's login command, to `/usr/local/bin/`, creates
`bigboxjump`, adds a `Match User bigboxjump` block to `/etc/ssh/sshd_config` (checked
with `sshd -t`, with the old file restored if that fails) and asks for the shared
password. Running it again updates the login command and the config block; registered
keys and the password stay.

## Changing the shared password

Do this when someone who knew it leaves:

```bash
ssh -t root@<jump-host> passwd bigboxjump
ssh root@<jump-host> ': > /home/bigboxjump/.ssh/authorized_keys'
```

Everyone else then runs setup again with the new password.

## Removing a laptop

Delete its line from `/home/bigboxjump/.ssh/authorized_keys`. Lines end with the
laptop's `user@hostname`.
