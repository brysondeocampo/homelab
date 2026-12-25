#!/usr/bin/env bash
# access-vps-and-pi.sh: SSH key + limited sudo for Claude on the VPS (my-vps), the Pi (lowraspi) or any other Debian machine.
# Run it in your own terminal: it prompts YOU for passwords; the agent never sees them.
set -euo pipefail

usage() { cat <<EOF
Usage:
  $0 key    USER@HOST           install this PC's SSH key (asks for that host's password once)
  $0 sudo   USER@HOST [full]    passwordless sudo for a fixed list of Tailscale update commands
                                ('full' = passwordless sudo for everything; not recommended)
  $0 revoke USER@HOST           remove the sudo rule again
EOF
exit 1; }

[[ $# -ge 2 ]] || usage
cmd=$1 target=$2 mode=${3:-limited}
user=${target%@*}
file=/etc/sudoers.d/90-claude-agent

case $cmd in
  key)
    ssh-copy-id -i ~/.ssh/id_ed25519.pub "$target"
    ssh -o BatchMode=yes "$target" true && echo "OK: key login works for $target"
    ;;
  sudo)
    if [[ $mode == full ]]; then
      rule="$user ALL=(root) NOPASSWD: ALL"
    else
      rule="$user ALL=(root) NOPASSWD: /usr/bin/apt-get update, /usr/bin/apt-get install --only-upgrade -y tailscale, /usr/bin/systemctl restart tailscaled"
    fi
    b64=$(printf '%s\n' "# managed by access-vps-and-pi.sh ($mode)" "$rule" | base64 -w0)
    # visudo -c checks the rule before it's installed, so a typo can't lock you out of sudo.
    ssh -t "$target" "t=\$(mktemp) && echo $b64 | base64 -d > \$t && sudo visudo -cf \$t && sudo install -m 0440 -o root -g root \$t $file; rm -f \$t"
    echo "Installed rule on $target:"; echo "  $rule"
    ;;
  revoke)
    ssh -t "$target" "sudo rm -f $file && echo 'removed $file'"
    ;;
  *) usage ;;
esac
