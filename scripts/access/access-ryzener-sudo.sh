#!/usr/bin/env bash
# access-ryzener-sudo.sh: passwordless sudo for Claude on THIS PC (ryzener), and it always runs out.
#   grant [minutes]        only the commands in ALLOWED below (default 60 min, max 1440)
#   grant-full [minutes]   any command, for one-off jobs (default 30 min, max 120)
#   revoke                 end it now
#   status                 show what is granted and until when
# Run it yourself in a terminal: sudo asks for YOUR password once; Claude never sees it.
# sudo itself enforces the end time (NOTAFTER), even across reboots; a timer also deletes the rule file then.
set -euo pipefail

# Commands allowed by "grant". Each must match exactly, arguments included. Never add a command that
# reads a file you or Claude can edit (e.g. "install <some file in your home>"): that would be root for anyone.
ALLOWED=(
  "/usr/bin/systemctl restart tailscaled"
  "/usr/bin/pacman -S --needed --noconfirm tailscale"
)

file=/etc/sudoers.d/90-claude-ryzener
user=$(id -un)
what=${1:-} min=${2:-}

[ "$(uname -n)" = ryzener ] || { echo "This script is only for ryzener (this is $(uname -n))."; exit 1; }
[ "$user" != root ] || { echo "Run it as your normal user, not with sudo."; exit 1; }

case $what in
  grant)      min=${min:-60}; max=1440 ;;
  grant-full) min=${min:-30}; max=120 ;;
  revoke)     sudo rm -f "$file"; sudo systemctl stop claude-sudo-expire.timer 2>/dev/null || true; echo "Revoked: Claude needs your password for sudo again."; exit 0 ;;
  status)     if sudo test -e "$file"; then sudo cat "$file"; echo "(now: $(date -u +%Y%m%d%H%M%SZ) UTC)"; else echo "Nothing granted."; fi; exit 0 ;;
  *)          sed -n 2,7p "$0"; exit 1 ;;
esac
[[ $min =~ ^[0-9]+$ ]] && [ "$min" -ge 1 ] && [ "$min" -le "$max" ] || { echo "Minutes must be 1 to $max."; exit 1; }

until=$(date -u -d "+$min minutes" +%Y%m%d%H%M%SZ)
if [ "$what" = grant-full ]; then
  echo "WARNING: for $min minutes, anything running as $user (Claude included) can run ANY command as root."
  read -rp "Type FULL to continue: " ok; [ "$ok" = FULL ] || { echo "Nothing changed."; exit 1; }
  cmds=ALL
else
  cmds=$(printf '%s, ' "${ALLOWED[@]}"); cmds=${cmds%, }
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
printf '# made by access-ryzener-sudo.sh (%s), ends %s UTC\n%s ALL=(root) NOTAFTER=%s NOPASSWD: %s\n' \
  "$what" "$until" "$user" "$until" "$cmds" > "$tmp"
# visudo checks the rule first, so a mistake can never break sudo on this PC
sudo visudo -cqf "$tmp" || { echo "The rule did not pass visudo. Nothing changed."; exit 1; }
sudo grep -qE '^[@#]includedir /etc/sudoers.d' /etc/sudoers || { echo "/etc/sudoers does not read /etc/sudoers.d. Nothing changed."; exit 1; }
sudo install -m 0440 -o root -g root "$tmp" "$file"
sudo systemctl stop claude-sudo-expire.timer 2>/dev/null || true
sudo systemd-run --quiet --unit=claude-sudo-expire --on-active="${min}m" /usr/bin/rm -f "$file" || true

echo "Granted until $(date -d "+$min minutes" '+%H:%M') ($what):"
[ "$cmds" = ALL ] && echo "  any command" || printf '  %s\n' "${ALLOWED[@]}"
