#!/bin/bash
# Remote Assist - turn SSH off on macOS: remove the helper key, restore password
# settings, put Remote Login back the way it was before Remote Assist (off unless
# it was already in use), drop the auto-off job and stop any tunnel.
# Optional first argument: the home folder whose key to remove (used by the timer).
TARGET_HOME="${1:-$HOME}"
AK="$TARGET_HOME/.ssh/authorized_keys"
DIR='/Library/Application Support/RemoteAssist'
PLIST='/Library/LaunchDaemons/com.remote-assist.autooff.plist'
SUDO=sudo; [ "$(id -u)" = 0 ] && SUDO=

if [ -f "$AK" ]; then
  grep -v ' remote-assist$' "$AK" > "$AK.tmp" || true
  cat "$AK.tmp" > "$AK" && rm -f "$AK.tmp"
fi
rm -f "$TARGET_HOME/.remote-assist-off" "$TARGET_HOME/.remote-assist-until"
was_on=0; grep -qx 'was_on=1' "$DIR/state" 2>/dev/null && was_on=1

[ -n "$SUDO" ] && echo "macOS will ask for your login password (typing is not shown)."
$SUDO rm -f /etc/ssh/sshd_config.d/000-remote-assist.conf
if [ "$was_on" = 1 ]; then
  msg="Remote Assist SSH is OFF (key removed). Remote Login was already on before, so it stays on."
else
  $SUDO systemsetup -f -setremotelogin off >/dev/null 2>&1 || {
    $SUDO launchctl bootout system/com.openssh.sshd 2>/dev/null || true
    $SUDO launchctl disable system/com.openssh.sshd
  }
  msg="Remote Assist SSH is OFF (key removed, Remote Login off)."
fi
$SUDO rm -rf "$DIR"
$SUDO pkill -f 'tcp@a.pinggy.io' 2>/dev/null || true
rm -f "$HOME/.remote-assist-tunnel"
echo "$msg"
# Last: when the auto-off job runs this, bootout ends the job (and this script).
if [ -f "$PLIST" ]; then $SUDO rm -f "$PLIST"; $SUDO launchctl bootout system/com.remote-assist.autooff 2>/dev/null || true; fi
