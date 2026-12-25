#!/usr/bin/env bash
# access-xeonserver-root.sh grant <host> [minutes]   temporary root for Claude on xeonserver (Proxmox has no sudo)
# access-xeonserver-root.sh revoke <host>            end it now
# Run it yourself on this PC; ssh asks for the server's root password. Nothing is installed on the server:
# it adds this PC's key to root's authorized_keys with an expiry time that sshd enforces (key expires, entry stays until revoke).
set -euo pipefail
what=${1:-} host=${2:-} min=${3:-120}
[[ $what =~ ^(grant|revoke)$ && -n $host && $host != -* && $min =~ ^[0-9]+$ ]] && [ "$min" -ge 1 ] && [ "$min" -le 1440 ] || { sed -n 2,5p "$0"; exit 1; }
key=$(cut -d' ' -f1,2 ~/.ssh/id_ed25519.pub)
remote=$(cat <<'R'
set -eu
f=$HOME/.ssh/authorized_keys; mkdir -p "$HOME/.ssh"; chmod 700 "$HOME/.ssh"; touch "$f"
rest=$(grep -v " claude-temporary$" "$f" || true)
case $rest in *"$key"*) echo "Note: this PC's key already has permanent root access here, so the time limit has no effect." ;; esac
if [ "$what" = grant ]; then
  until=$(date -d "+$min minutes" +%Y%m%d%H%M)
  line="expiry-time=\"$until\",from=\"<LAN_CIDR>,100.64.0.0/10,fe80:*\",no-agent-forwarding,no-X11-forwarding $key claude-temporary"
  rest="${rest:+$rest
}$line"
fi
# write in place: on Proxmox this file is a link into /etc/pve
printf '%s' "${rest:+$rest
}" > "$f"
if [ "$what" = grant ]; then echo "GRANTED on $(uname -n) for $min minutes"; else echo "REVOKED on $(uname -n)"; fi
R
)
exec ssh ${SSH_OPTS:-} "root@$host" "what=$what min=$min key='$key'; $remote"
