# Homelab

A self-hosted home infrastructure: a Proxmox server for my photos, files and media, a Raspberry Pi that keeps
the home network reachable from anywhere, and a cloud VPS running my own Tailscale control server (Headscale).
Everything is reachable from my laptop and phone without needing any open ports on the home router.

This repo documents how it's built and why, with the real configs and scripts (secrets, IPs and domains replaced
by `<PLACEHOLDERS>`).

## What it does
- **Photo library and cloud storage**: Immich (Google Photos replacement) and Nextcloud, on my own hardware.
- **Media server**: Jellyfin, streamed at home or anywhere over the tailnet.
- **Private network everywhere**: a self-hosted Headscale control plane; every device joins one encrypted mesh.
  The Pi routes the home LAN into it and works as an exit node, so the phone reaches home services on any Wi-Fi.
- **Ad blocking**: Pi-hole, reachable only over the tailnet.
- **Automatic, change-aware backups**: the Pi checks the server for changes, wakes the machines if they're off,
  backs up to an external drive with restic, then powers off only what it woke. Telegram alerts on failure.

## Architecture
```mermaid
flowchart LR
  subgraph Internet
    VPS["VPS (IONOS)<br/>Headscale + Caddy (HTTPS)<br/>exit node"]
  end
  subgraph Away["Away from home"]
    Laptop["Laptop (Arch)<br/>daily driver"]
    Phone["iPhone"]
    LS["Laptop server<br/>tag:server"]
  end
  subgraph Home["Home LAN"]
    Pi["Raspberry Pi 5<br/>subnet router + exit node<br/>Pi-hole, Syncthing, Uptime Kuma, UpSnap"]
    PVE["xeonserver: Proxmox VE<br/>ZFS RAIDZ1 · LXC containers<br/>Immich, Nextcloud, Jellyfin, File Browser"]
    PC["ryzener: desktop<br/>USB backup drive (restic)"]
  end
  Laptop & Phone & LS & Pi & PC & PVE -. "control (coordination only)" .-> VPS
  Laptop & Phone == "WireGuard mesh" ==> Pi
  Pi -- "LAN route" --> PVE
  Pi -- "orchestrates backup · Wake-on-LAN" --> PVE
  Pi -- "Wake-on-LAN" --> PC
  PC -- "read-only SFTP pull" --> PVE
```
The VPS only coordinates: traffic between devices goes directly over WireGuard (or through the VPS's relay as a fallback).

## Hardware
| Machine | Hardware | Role |
|---|---|---|
| **xeonserver** | Dell Precision T7600, Xeon E5-2630 (24 threads), 15 GB RAM; 120 GB SSD + 3× 1 TB in ZFS RAIDZ1 | Proxmox VE host for all apps |
| **lowraspi** | Raspberry Pi 5, always on | Subnet router, exit node, DNS, monitoring, backup orchestrator |
| **my-vps** | IONOS VPS, 2 vCPU, Debian 12 | Headscale control server behind Caddy, second exit node |
| **ryzener** | Ryzen 5 3600 desktop, Arch Linux | Main workstation; holds the backup drive |
| Laptop (Arch) and iPhone | — | How I reach everything when I'm away |
| Laptop server | — | Isolated box on the tailnet (`tag:server`) |

## Services
| Service | Where | Why |
|---|---|---|
| Immich | xeonserver, container 100 | Photo backup from the phone, face/object search, timeline |
| Nextcloud | xeonserver, container 100 | Files and sync |
| Jellyfin | xeonserver, container 102 | Media streaming |
| File Browser | xeonserver | Web file manager for the media pool |
| Headscale + Caddy | VPS | Self-hosted Tailscale control server with automatic HTTPS |
| Pi-hole | Pi (tailnet only) | DNS-level ad and tracker blocking for devices that opt in |
| Syncthing | Pi | Peer-to-peer file sync |
| Uptime Kuma | Pi | Uptime monitoring |
| UpSnap | Pi | Wake-on-LAN dashboard |
| Portainer | Pi + VPS agent | Container management |

## Write-ups
- [Networking](docs/networking.md): Headscale, subnet routing, exit nodes, DNS, and why no ports are open at home.
- [Access control](docs/access-control.md): default-deny ACLs, tagged servers, a second user with ping-only visibility.
- [Backups](docs/backups.md): change detection with ZFS, Wake-on-LAN orchestration, restic, restore testing, a real bug and its fix.
- [Security model](docs/security.md): forced-command SSH keys, read-only backup access, expiring admin access.

## Repo layout
```
configs/xeonserver/proxmox/   Proxmox container configs, storage, network
configs/xeonserver/apps/      docker-compose files (+ .env.example) for each app
configs/pi/                   Pi services
configs/vps/headscale/        Headscale config, ACL policy, Caddyfile
scripts/backup/               the backup system: server agent, Pi orchestrator, PC backup + systemd timers
scripts/access/               scripts that grant temporary, auto-expiring admin access
```

## Tools and skills used
Proxmox VE · LXC · ZFS (RAIDZ1, snapshots) · Docker Compose · Tailscale / Headscale · WireGuard · Caddy · Pi-hole ·
restic · sshfs/SFTP · systemd timers and units · polkit · sudoers · Bash · Python · Wake-on-LAN · Linux (Debian, Arch)
