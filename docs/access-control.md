# Access control

Policy: [`configs/vps/headscale/policy.hujson`](../configs/vps/headscale/policy.hujson). Headscale enforces it on
every device, and anything not explicitly allowed is denied.

## Requirements
1. My own devices reach each other, the home LAN and the exit nodes.
2. **Laptop servers** (tagged `tag:server`) are isolated: they may reach each other and the internet, but not the
   LAN or anyone's personal devices over the tailnet. (It sits on the home network, so true isolation also needs a separate
   VLAN or guest network: ACLs only govern tailnet traffic.)
3. A **second user** shares the tailnet. They can use the laptop servers and the exit nodes, but **no device of
   mine can reach theirs**, and they can't reach the LAN.
4. The two users can still **see each other's devices online**: ping only, no SSH, no other ports.

## How the policy meets them
| Rule | Requirement |
|---|---|
| `user-a@ → user-a@, tag:server, autogroup:internet` | 1 |
| `user-a@ → <LAN_ROUTE>` | 1 (the Pi's subnet route) |
| `tag:server → tag:server, autogroup:internet` | 2 |
| `user-b@ → tag:server, autogroup:internet` | 3 |
| `proto: icmp` both ways between the users | 4 |

Tags have owners (`tagOwners`), so only my account can create a server node. Servers join with a pre-auth key that
carries the tag, which makes them owned by the tag instead of a person.

## Process
Every policy change is checked with `headscale policy check` before it's loaded (a `SIGHUP` reload, no restart),
and the previous file is kept as a dated backup so a bad change can be rolled back in seconds.
