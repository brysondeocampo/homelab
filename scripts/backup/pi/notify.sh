#!/usr/bin/env bash
# notify.sh "message"   send yourself a Telegram message (send only, it never reads or obeys replies)
# notify.sh --setup     run once yourself: asks for the bot token (hidden) and finds your chat
# notify.sh --remove    delete the saved token
# The token is stored only in ~/.config/notify/telegram (readable by you alone). Never print it.
set -uo pipefail
conf=${XDG_CONFIG_HOME:-$HOME/.config}/notify/telegram
api=${TELEGRAM_API:-https://api.telegram.org}
# the token goes to curl through a pipe, so it never shows up in the process list
call() { local method=$1; shift; printf 'url = "%s/bot%s/%s"\n' "$api" "$token" "$method" | curl -sS -m 20 -K - "$@" 2>/dev/null; }

pick() { python3 -c '
import json,sys
try: d=json.load(sys.stdin)
except ValueError: d={}
what=sys.argv[1]
if what=="ok": print("true" if d.get("ok") else "false")
elif what=="name": print((d.get("result") or {}).get("username","") if d.get("ok") else "")
else:
    ids=[m["chat"]["id"] for u in d.get("result") or [] if (m:=u.get("message")) and m.get("text")==sys.argv[2] and m["chat"]["type"]=="private"]
    print(ids[-1] if ids else "")' "$@"; }

case "${1:-}" in
  --setup)
    [ -t 0 ] || [ -n "${TELEGRAM_API:-}" ] || { echo "Run this yourself in a terminal."; exit 1; }
    read -rsp "Paste the bot token (it stays hidden), then Enter: " token; echo
    [[ $token =~ ^[0-9]+:[A-Za-z0-9_-]+$ ]] || { echo "That doesn't look like a bot token. Nothing saved."; exit 1; }
    name=$(call getMe | pick name)
    [ -n "$name" ] || { echo "Telegram didn't accept that token. Nothing saved."; exit 1; }
    code=$((RANDOM % 9000 + 1000))
    echo "Found @$name. On your phone, open https://t.me/$name, press Start, then send it this number: $code"
    chat=
    for _ in $(seq 60); do
      chat=$(call getUpdates | pick chat "$code")
      [ -n "$chat" ] && break; sleep 2
    done
    [ -n "$chat" ] || { echo "Didn't get the number within 2 minutes. Nothing saved, run it again."; exit 1; }
    mkdir -p "$(dirname "$conf")"; chmod 700 "$(dirname "$conf")"
    (umask 077; printf '%s\n%s\n' "$token" "$chat" > "$conf")
    exec "$0" "Connected. Claude can now send you updates here." ;;
  --remove) rm -f "$conf"; echo "Removed. You can also delete the bot with /revoke or /deletebot in @BotFather." ;;
  ""|-h|--help) sed -n 2,5p "$0" ;;
  *)
    [ -r "$conf" ] || { echo "not set up: run scripts/notify.sh --setup"; exit 1; }
    { read -r token; read -r chat; } < "$conf"
    if [ "$(call sendMessage --data-urlencode "chat_id=$chat" --data-urlencode "text=$*" | pick ok)" = true ]; then echo sent; else echo "not sent"; exit 1; fi ;;
esac
