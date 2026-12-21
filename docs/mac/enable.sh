#!/bin/bash
# Remote Assist - enable SSH (Remote Login) on macOS: key login only, password login off,
# turns itself off automatically once unused for IDLE_HOURS hours, and after MAX_HOURS at the latest.
# Run in Terminal:  curl -fsSL https://daiyuanhao.github.io/remote-assist/mac/enable.sh | bash
set -e
SITE='https://daiyuanhao.github.io/remote-assist'
PUBKEY='ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDLqYWGYCPVL+ZH6OLpO8RxXK4n4MJfU1Vy15n2kYptRr0DoI7UW4q0+Bf5pB0t8aXNH96qvpb5j6QEXMMWjAehQn61sofvVGOiRbFG2FgwPl+yxEMjt3TAGuoSq+81ctxyrrARBgdwOn78VUAEpNTO0Jdzqqt2txUg56QUU/03azR0DYwmC4gHKAJlM0fER3bG04PhK0m9SJjkS80ncFxfp5ItlZh6oZiOjaiIZ2fq72T5VF63+jWo7amuvclpD27S27njUdbjchTnU8JKJcYZ8s8S1QXcNjpdsVnZwNkPHtAkUnrvnwDOYVpkpUMpvFeQNpgpAiiZFVKUYHz9WGLuw+h9IxnCOto5Wq1MzyI+F/WAy24WaOASvuVhPZiEL4YelP66g5xr4Bcjv3NdHkI0Eu6xcuXfupzy54LxfKCHDpl2K3PIAgQqB/DIkTbEralJxmv+iO7cpw4ukjESK6Eq+fJrWubNO8Bj7fLhiVof+6c90TF9QApWrNeNiJZjCgk= remote-assist'
IDLE_HOURS=2   # off this long after the helper's last command (its ra moves the time on each use)
MAX_HOURS=12   # hard limit: ra cannot move auto-off past it; only running this script again resets it
DIR='/Library/Application Support/RemoteAssist'
PLIST='/Library/LaunchDaemons/com.remote-assist.autooff.plist'

[ "$(id -u)" = 0 ] && { echo "Run this as your normal user (without sudo); it asks for your password when needed."; exit 1; }

mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys" && chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF "$PUBKEY" "$HOME/.ssh/authorized_keys" || echo "$PUBKEY" >> "$HOME/.ssh/authorized_keys"

echo "macOS will ask for your login password (typing is not shown)."
sudo -v

# Remember whether Remote Login was already on, so turning off restores that
# instead of breaking SSH the owner already used. Only on the first run.
sudo mkdir -p "$DIR"
if [ ! -f "$DIR/state" ]; then
  was_on=0; nc -z -G 2 127.0.0.1 22 2>/dev/null && was_on=1
  echo "was_on=$was_on" | sudo tee "$DIR/state" >/dev/null
fi

# Password login off. Files in sshd_config.d are read in name order and the
# first value wins, so 000- goes before the system's 100-macos.conf.
grep -q '^Include /etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || { echo "This macOS is too old for Remote Assist (no sshd_config.d)."; exit 1; }
printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' | sudo tee /etc/ssh/sshd_config.d/000-remote-assist.conf >/dev/null

if ! sudo systemsetup -setremotelogin on >/dev/null 2>&1; then
  sudo launchctl enable system/com.openssh.sshd
  sudo launchctl bootstrap system /System/Library/LaunchDaemons/ssh.plist 2>/dev/null || true
fi

# Auto off: a launchd job checks the deadline every minute and at boot, so it
# still fires if the Mac was asleep or switched off at that time.
# The helper (no sudo) can move the deadline later by writing an epoch time to
# ~/.remote-assist-until, which its ra does on every use, but never past the hard
# limit in cap; and it can bring it forward with ~/.remote-assist-off.
# Only rerunning this script resets the hard limit.
AUTO_OFF='not scheduled'
if sudo curl -fsSL "$SITE/mac/disable.sh" -o "$DIR/disable.sh"; then
  now=$(date +%s); deadline=$(( now + IDLE_HOURS * 3600 )); cap=$(( now + MAX_HOURS * 3600 ))
  echo "$deadline" | sudo tee "$DIR/deadline" >/dev/null
  echo "$cap" | sudo tee "$DIR/cap" >/dev/null
  echo "$HOME" | sudo tee "$DIR/home" >/dev/null
  rm -f "$HOME/.remote-assist-off" "$HOME/.remote-assist-until"
  sudo tee "$DIR/autooff.sh" >/dev/null <<'SH'
#!/bin/bash
# Run by launchd as root every minute. Off at max(deadline, ~/.remote-assist-until), never
# later than cap, or earlier if ~/.remote-assist-off says so. The argument is only for tests.
D="${1:-/Library/Application Support/RemoteAssist}"
dl=$(cat "$D/deadline" 2>/dev/null) || exit 0
cap=$(cat "$D/cap" 2>/dev/null) || cap=$dl
h=$(cat "$D/home" 2>/dev/null)
# Files in the user's home: read a few bytes of a plain file only (a FIFO would block this job).
num() { [ -f "$1" ] && [ ! -L "$1" ] && head -c 11 "$1" 2>/dev/null | tr -dc 0-9; }
u=$(num "$h/.remote-assist-until"); [ -n "$u" ] && [ "$u" -gt "$dl" ] && dl=$u
[ "$dl" -gt "$cap" ] && dl=$cap
u=$(num "$h/.remote-assist-off"); [ -n "$u" ] && [ "$u" -lt "$dl" ] && dl=$u
[ "$(date +%s)" -ge "$dl" ] && exec /bin/bash "$D/disable.sh" "$h"
exit 0
SH
  sudo tee "$PLIST" >/dev/null <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.remote-assist.autooff</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$DIR/autooff.sh</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
</dict></plist>
PL
  sudo launchctl bootout system "$PLIST" 2>/dev/null || true
  sudo launchctl bootstrap system "$PLIST" && AUTO_OFF="after $IDLE_HOURS h without use, by $(date -r "$cap" '+%Y-%m-%d %H:%M') at the latest"
fi

sleep 1
if nc -z -G 2 127.0.0.1 22 2>/dev/null; then
  echo ""
  echo "Remote Assist SSH is ON (key only, password login off)."
  echo "  user        : $(whoami)"
  echo "  host        : $(ifconfig | awk '/inet / && $2 !~ /^(127\.|169\.254\.)/ {printf "%s ", $2}')"
  echo "  fingerprint : $(ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')"
  echo "  auto off    : $AUTO_OFF"
  # One ready-made ra check line per address on the clipboard, so nothing has to be retyped or screenshotted.
  fp=$(ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')
  for ip in $(ifconfig | awk '/inet / && $2 !~ /^(127\.|169\.254\.)/ {print $2}'); do echo "ra check $(whoami)@$ip $fp"; done | pbcopy 2>/dev/null \
    && echo "  Copied to the clipboard. Paste it into a chat to the person helping you." \
    || echo "  Send the user, host and fingerprint lines to the person helping you."
else
  echo ""
  echo "Remote Login did not start. Open System Settings > General > Sharing and turn on Remote Login, then run this again."
  exit 1
fi
