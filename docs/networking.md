# Networking

## Goal
Reach every service at home from anywhere, on any network, without opening ports on the home router
and without depending on a third-party account.

## Self-hosted control plane: Headscale
Tailscale clients need a coordination server that hands out keys, addresses and the ACL policy.
Instead of Tailscale's hosted service I run **Headscale** on a small VPS:

- `configs/vps/headscale/docker-compose.yml`: Headscale (read-only root filesystem, bound to localhost) + **Caddy** in front
  for automatic Let's Encrypt HTTPS. Only 80/443 (HTTPS) and 3478/udp (STUN) are public.
- `config.yaml`: tailnet range `100.64.0.0/10`, MagicDNS, the ACL policy file, an embedded DERP relay as fallback.
- The VPS only coordinates. Device-to-device traffic is end-to-end WireGuard, direct where NAT allows it.
- Upgrades go one minor version at a time (Headscale doesn't support skipping or downgrading), with the data
  directory backed up first.

## The Pi as the bridge into the LAN
The Raspberry Pi 5 is always on and does three jobs on the tailnet:
- **Subnet router**: advertises the home LAN route, so tailnet devices can reach machines that don't run Tailscale.
- **Exit node**: my phone and laptop can send all traffic through home (useful on public Wi-Fi). The VPS is a second exit node.
- **DNS**: Pi-hole listens only on the Pi's tailnet address (`configs/pi/pihole`), not on the LAN. The tailnet's
  default DNS is a public resolver (MagicDNS on top), so DNS keeps working if the Pi is down; devices opt in to Pi-hole.

Routes and exit nodes must be approved on the server, and the ACL policy decides who may use them.

## How devices connect
| Device | Path |
|---|---|
| Laptop / iPhone at home | Direct on the LAN, or over the tailnet |
| Laptop / iPhone away | Tailnet → Pi subnet route → LAN services; optional exit node for all traffic |
| Laptop server | On the home network. Over the tailnet, ACLs limit it to other servers and exit nodes. ACLs don't cover direct LAN traffic, so full isolation would need a separate VLAN or guest network (next step) |
| xeonserver | Its own tailnet node plus a static LAN address; the containers have static LAN addresses |

## Lessons learned
- The dependency chain is **VPS → Pi → LAN → server**: when remote access breaks, check in that order.
  A real outage turned out to be an unplugged Ethernet cable on the Pi; persistent journald logs now make that easy to see.
- Any change that could cut off remote access (restarting `tailscaled`, routes, ACLs) gets a recovery path first,
  e.g. the VPS's public SSH as a fallback.
