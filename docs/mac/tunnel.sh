#!/bin/bash
# Remote Assist - reach this Mac from another network through a Pinggy TCP tunnel.
# Run AFTER enable.sh:  curl -fsSL https://daiyuanhao.github.io/remote-assist/mac/tunnel.sh | bash
# Safety: refuses unless Remote Assist SSH is on (key only, password off, auto-off set).
# The tunnel stops when this window is closed (or Ctrl+C), when SSH is turned off, or at auto-off time.
# Pinggy drops a free tunnel after 60 minutes and the next one gets a new address. To keep the
# helper connected, a second tunnel is opened every 30 minutes while the previous one still works,
# and its address is written to ~/.remote-assist-tunnel, where the helper's `ra` reads it.
PLIST='/Library/LaunchDaemons/com.remote-assist.autooff.plist'

ready() {
  [ -f /etc/ssh/sshd_config.d/000-remote-assist.conf ] && [ -f "$PLIST" ] && nc -z -G 2 127.0.0.1 22 2>/dev/null
}
ready || { echo "Remote Assist SSH is not on. Run the enable command first, then this one."; exit 1; }
# Pinggy only accepts publickey (any key). Use a throwaway key so no personal key is offered.
TKEY="${TMPDIR:-/tmp}/remote-assist-tunnel_key"
[ -f "$TKEY" ] || ssh-keygen -q -t ed25519 -N '' -C remote-assist-tunnel -f "$TKEY"
FP=$(ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')

ROTATE=1800
STATE="$HOME/.remote-assist-tunnel"
D=$(mktemp -d "${TMPDIR:-/tmp}/remote-assist-tunnel.XXXXXX")
cur=; old=; pend=; n=0; fails=0; up_at=0; next_try=0
alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }
noise() { grep -v 'post-quantum\|store now, decrypt later\|may need to be upgraded\|openssh.com/pq\|Permanently added'; }
# Put a ready-made ra check line on the clipboard; succeeds if that worked.
copy_line() { echo "ra check $(whoami)@$1 $FP" | pbcopy 2>/dev/null; }
lines() {
  echo "  user        : $(whoami)"
  echo "  host        : $1"
  echo "  fingerprint : $FP"
}
# shellcheck disable=SC2317  # reached through the traps
finish() {
  trap - EXIT INT TERM HUP
  kill $cur $old $pend 2>/dev/null
  rm -rf "$D" "$STATE"
  echo "Remote Assist tunnel is OFF."
  exit 0
}
trap finish EXIT INT TERM HUP

echo "Opening tunnel... keep this window open. Press Ctrl+C or close it to stop the tunnel."
while ready; do
  now=$(date +%s)
  if [ -n "$pend" ]; then
    addr=$(sed -n 's#.*tcp://\([^[:space:]:]*\):\([0-9][0-9]*\).*#\1:\2#p' "$D/$n.log" | head -1)
    if [ -n "$addr" ]; then
      echo ""
      if [ "$n" = 1 ]; then
        echo "Remote Assist tunnel is ON."
        lines "$addr"
        if copy_line "$addr"; then echo "  Copied to the clipboard. Paste it into a chat to the person helping you."
        else echo "  Send these three lines to the person helping you."; fi
        echo "  Keep this window open: the address renews itself and the helper follows it."
      elif alive "$cur"; then
        echo "Tunnel address renewed at $(date +%H:%M). The helper follows it automatically; nothing to send."
        lines "$addr"
      else
        echo "The tunnel was interrupted. Send these three lines to the person helping you again."
        lines "$addr"
        copy_line "$addr" && echo "  Copied to the clipboard again. Paste it into the chat."
      fi
      alive "$old" && kill "$old"
      old=$cur; cur=$pend; pend=; up_at=$now; fails=0
      echo "$addr" > "$STATE"
    elif ! alive "$pend"; then
      noise < "$D/$n.log" | sed 's/^/  [ssh] /'
      pend=; fails=$((fails + 1))
      wait_s=$((5 << (fails > 6 ? 6 : fails - 1))); [ "$wait_s" -gt 300 ] && wait_s=300
      next_try=$((now + wait_s))
      if alive "$cur"; then echo "Could not open the next tunnel yet; the current address still works. Retrying in ${wait_s}s."
      else echo "Tunnel closed. Reconnecting in ${wait_s}s (the address will change)..."; fi
    fi
  elif [ "$now" -ge "$next_try" ] && { ! alive "$cur" || [ $((now - up_at)) -ge "$ROTATE" ]; }; then
    n=$((n + 1))
    ssh -T -p 443 -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o IdentitiesOnly=yes -i "$TKEY" -o ConnectTimeout=15 \
        -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -R0:localhost:22 tcp@a.pinggy.io \
        > "$D/$n.log" 2>&1 </dev/null &
    pend=$!
  fi
  sleep 2
done
