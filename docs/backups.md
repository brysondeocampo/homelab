# Backups

Scripts: [`scripts/backup/`](../scripts/backup/).

## Constraints
- The backup drive (5 TB USB) has to stay on my desktop, because that's where I use it.
- Neither the server nor the desktop is always on, and the server often goes days without changes.
- No backup should run (or wake anything) when nothing changed.
- A machine that was already on must stay on; one the job woke up must go back off. Never power off a machine someone is using.

## Design
Three small programs, one per machine, coordinated by the always-on Pi:

| Program | Runs on | Job |
|---|---|---|
| `backup-agent` | Proxmox server | `changed`: has anything changed since the last finished backup? `prepare`: ZFS snapshot + container copies + `/etc` archive. `done`: record success. `poweroff`: only if no container runs and nobody is logged in. |
| `xeon-orchestrate` | Pi | The whole run, plus an hourly `poll` so it knows about changes while the server is on |
| `xeon-backup` + `pc-agent` | Desktop | restic backup from the server over read-only SFTP; `pc-agent` is the only thing the Pi may run here |

Daily at 3 AM (`xeon-run.timer`, `Persistent=true` so a missed run catches up):
1. Was anything changed? (stored result of the last poll, or ask the server if it's up). No change → done, nothing wakes.
2. Wake the desktop with Wake-on-LAN if it's off. Is the drive connected? If not, skip, and alert if the last good backup is over a week old.
3. Wake the server if it's off. `prepare` takes snapshot `daily-YYYY-MM-DD_HHMM`.
4. The desktop runs restic against **that exact snapshot**, so every app is backed up from the same moment.
5. `done` on the server, then power off only the machines this run woke (each checks it isn't in use first).
6. Any failure → Telegram alert; the `EXIT` trap still powers off what was woken.

## Change detection
- **ZFS** tracks it for free: `zfs get written@<last-snapshot>` gives the bytes written since the last backed-up
  snapshot, across every dataset, instantly.
- **`/etc`**: a SHA-256 of a normalized tar stream (fixed mtimes and owners), ignoring files Proxmox rewrites every
  few seconds (`lrm_status`, cluster locks).
- Container disks are re-exported with `vzdump` only when they changed.

## restic
- Read-only `sshfs` mounts of the ZFS snapshot directories (`.zfs/snapshot/<name>`), so the source can't change
  mid-backup and the backup key can't write.
- `--ignore-inode --ignore-ctime`: sshfs has no stable inode numbers, so files are compared by size and mtime;
  otherwise every run would re-read everything.
- Retention: 7 daily, 4 weekly, 6 monthly. `restic check` weekly and after the first run.
- First run: 445k files, 258 GB in 2h20m. A run with almost no changes: under 10 minutes.

## A real bug: unreadable symlinks
The first full run finished but exited with code 3: **555 symlinks in `/etc` could not be read** over the
read-only SFTP mount (`readlink: operation not permitted`). The data was all there, but the job correctly treated
it as a failure and never marked the backup done.

Fix: the server-side agent now writes `/etc` as a single `etc.tar` during `prepare` (root, mode 600). tar keeps
symlinks, owners and permissions exactly, which is also better for restores. The second run: 12 new files,
`restic check` passed, the backup was recorded and the Telegram "first backup finished" message arrived.

## Restore testing
A backup isn't real until a restore works. Tested from the backup drive:
| Restored | Check |
|---|---|
| A 2006 photo from Immich | valid JPEG, complete |
| Nextcloud config | complete |
| `etc.tar` | 1,685 entries including all 711 symlinks, owners and modes kept |
| A 12 GB container archive | streamed end to end with `restic dump`, 225k entries, no errors; its `docker-compose.yml` extracted and parsed |

## Testing before deploying
The orchestrator reads every host, key and path from environment overrides, so I ran it against fake hosts
through 10 scenarios before touching real machines: both off, both on, nothing changed, drive missing,
backup failure, a user logging in mid-run, server never polled, snapshot failure, server won't wake.
