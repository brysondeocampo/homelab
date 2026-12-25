# Security model

Principle: every automated path gets the **least power that does the job**, and human admin access is
temporary.

## Forced-command SSH keys
Automation never gets a shell. Each key in `authorized_keys` is pinned to one program and one source address:
```
restrict,command="/usr/local/sbin/backup-agent",from="<PI_LAN_IP>,<PI_TAILNET_IP>" ssh-ed25519 ... pi-orchestrate
restrict,command="internal-sftp -R",from="<LAN_CIDR>,100.64.0.0/10"               ssh-ed25519 ... backup-readonly
```
- The Pi's key can only run `backup-agent`, which accepts four fixed subcommands and validates the snapshot name
  with a strict regex. Anything else prints usage and exits.
- The backup key gets **read-only SFTP** (`-R`): it can read the snapshots but can't write, and can't get a shell.
  Tested: listing works, uploads are denied, `ssh` gets "This service allows sftp connections only."
- The same pattern on the desktop: the Pi's key can only run `pc-agent`.

## No sudo for routine automation
On the desktop, a narrow **polkit** rule (`scripts/backup/pc/50-xeon-backup.rules`) lets my user mount the drive,
hold a sleep inhibitor during the backup, and power off. That's everything the backup needs, without sudo.

## Temporary admin access
The scripts in `scripts/access/` give admin rights that **expire on their own**:
- `access-ryzener-sudo.sh`: writes a sudoers drop-in with `NOTAFTER=<UTC time>` (sudo itself refuses after it),
  validates it with `visudo -c`, and schedules a `systemd-run` timer that deletes it. A limited mode allows only a
  fixed list of exact commands.
- `access-xeonserver-root.sh`: adds an SSH key with OpenSSH's `expiry-time` option (Proxmox has no sudo).
- `access-vps-and-pi.sh`: installs a key and a sudo rule limited to exact commands (e.g. upgrading one package).

## Other habits
- Secrets never go in git: configs use `${VARIABLES}` from `.env` files, committed only as `.env.example`.
- Config files get a dated `.bak` copy before every edit; Proxmox guests get a snapshot before changes.
- Services bind to the narrowest interface they need (Headscale to localhost behind Caddy, Pi-hole to the tailnet IP only).
- Containers are unprivileged LXCs.
