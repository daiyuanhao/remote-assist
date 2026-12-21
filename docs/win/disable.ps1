# Remote Assist - turn SSH off on Windows: remove the helper key, restore
# password settings, put sshd back the way it was before Remote Assist
# (stopped and disabled if it was not in use), drop the firewall rule, timer and tunnel.
# Optional first argument: the user profile whose key to remove (used by the timer).
$ErrorActionPreference = 'Continue'
$UserHome = if ($args.Count -and $args[0]) { $args[0] } else { $env:USERPROFILE }
$SshDir = Join-Path $env:ProgramData 'ssh'
$StateFile = Join-Path $SshDir 'remote-assist-state.txt'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Run as administrator (Win+R, paste, Ctrl+Shift+Enter).' -ForegroundColor Red; return }

foreach ($path in (Join-Path $SshDir 'administrators_authorized_keys'), (Join-Path $UserHome '.ssh\authorized_keys')) {
  if (Test-Path $path) {
    $keep = @(Get-Content $path | Where-Object { $_ -notmatch ' remote-assist$' })
    if ($keep.Count) { Set-Content -Path $path -Value $keep -Encoding ascii } else { Remove-Item $path -Force }
  }
}
$cfg = Join-Path $SshDir 'sshd_config'
if (Test-Path $cfg) { Set-Content -Path $cfg -Value @(Get-Content $cfg | Where-Object { $_ -notmatch '# remote-assist$' }) -Encoding ascii }

# Previous sshd state; without a state file (older versions) assume it was off.
$prev = @{ StartType = 'Disabled'; Status = 'Stopped' }
if (Test-Path $StateFile) {
  foreach ($l in Get-Content $StateFile) { $k, $v = $l -split '=', 2; if ($v) { $prev[$k] = $v } }
}
if ($prev.StartType -eq 'none') { $prev.StartType = 'Disabled' }

Remove-NetFirewallRule -Name 'RemoteAssist-SSH' -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName 'RemoteAssist-AutoOff' -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item (Join-Path $SshDir 'remote-assist-tunnel_key*'), $StateFile, (Join-Path $SshDir 'remote-assist-deadline.txt'), (Join-Path $SshDir 'remote-assist-cap.txt'), (Join-Path $SshDir 'remote-assist-tunnel.txt') -Force -ErrorAction SilentlyContinue
# Stop any Pinggy tunnel started by tunnel.ps1.
Get-CimInstance Win32_Process -Filter "Name='ssh.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'a\.pinggy\.io' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

if ($prev.Status -eq 'Running') {
  Write-Host 'Remote Assist SSH is OFF (key removed). sshd was already in use before, so it stays on with its own settings.' -ForegroundColor Green
  Set-Service sshd -StartupType $prev.StartType -ErrorAction SilentlyContinue
  Restart-Service sshd -Force -ErrorAction SilentlyContinue
} else {
  Write-Host 'Remote Assist SSH is OFF (key removed, service stopped and disabled).' -ForegroundColor Green
  Stop-Service sshd -Force -ErrorAction SilentlyContinue
  Set-Service sshd -StartupType $prev.StartType -ErrorAction SilentlyContinue
}
Remove-Item (Join-Path $SshDir 'remote-assist-disable.ps1') -Force -ErrorAction SilentlyContinue
