# Remote Assist - enable SSH on Windows: key login only, password login off,
# turns itself off automatically once unused for $IdleHours hours, and after $MaxHours hours at the latest.
# Run elevated:  irm https://daiyuanhao.github.io/remote-assist/win/enable.ps1 | iex
$ErrorActionPreference = 'Stop'
$Site = 'https://daiyuanhao.github.io/remote-assist'
$PubKey = 'ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQDLqYWGYCPVL+ZH6OLpO8RxXK4n4MJfU1Vy15n2kYptRr0DoI7UW4q0+Bf5pB0t8aXNH96qvpb5j6QEXMMWjAehQn61sofvVGOiRbFG2FgwPl+yxEMjt3TAGuoSq+81ctxyrrARBgdwOn78VUAEpNTO0Jdzqqt2txUg56QUU/03azR0DYwmC4gHKAJlM0fER3bG04PhK0m9SJjkS80ncFxfp5ItlZh6oZiOjaiIZ2fq72T5VF63+jWo7amuvclpD27S27njUdbjchTnU8JKJcYZ8s8S1QXcNjpdsVnZwNkPHtAkUnrvnwDOYVpkpUMpvFeQNpgpAiiZFVKUYHz9WGLuw+h9IxnCOto5Wq1MzyI+F/WAy24WaOASvuVhPZiEL4YelP66g5xr4Bcjv3NdHkI0Eu6xcuXfupzy54LxfKCHDpl2K3PIAgQqB/DIkTbEralJxmv+iO7cpw4ukjESK6Eq+fJrWubNO8Bj7fLhiVof+6c90TF9QApWrNeNiJZjCgk= remote-assist'
$IdleHours = 2   # off this long after the helper's last command (its `ra` moves the time on each use)
$MaxHours = 12   # hard limit: `ra` never moves auto-off past this; only running this script again resets it
$SshDir = Join-Path $env:ProgramData 'ssh'
$RuleName = 'RemoteAssist-SSH'
$TaskName = 'RemoteAssist-AutoOff'
$StateFile = Join-Path $SshDir 'remote-assist-state.txt'
$DeadlineFile = Join-Path $SshDir 'remote-assist-deadline.txt'
$CapFile = Join-Path $SshDir 'remote-assist-cap.txt'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  Write-Host 'Not running as administrator. Press Win+R, paste the command, then press Ctrl+Shift+Enter.' -ForegroundColor Red
  Write-Host 'If that does not work: right-click Start > Terminal (Admin) or Windows PowerShell (Admin), paste, Enter.' -ForegroundColor Red
  return
}

# Remember how sshd was before we touched it, so turning off restores that
# instead of disabling an SSH server the owner already used. Only on the first run.
$svc = Get-Service sshd -ErrorAction SilentlyContinue
if (-not (Test-Path $StateFile)) {
  if (-not (Test-Path $SshDir)) { New-Item -ItemType Directory -Path $SshDir -Force | Out-Null }
  if ($svc) { $state = @('StartType=' + $svc.StartType, 'Status=' + $svc.Status) } else { $state = @('StartType=none', 'Status=none') }
  Set-Content -Path $StateFile -Value $state -Encoding ascii
}

if (-not $svc) {
  Write-Host 'Installing OpenSSH Server (can take a few minutes)...'
  Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' | Out-Null
}
Set-Service sshd -StartupType Automatic
Start-Service sshd   # first start also creates sshd_config and host keys

# Password login off. sshd uses the first value it reads, so the block goes on top.
$cfg = Join-Path $SshDir 'sshd_config'
$body = @(Get-Content $cfg | Where-Object { $_ -notmatch '# remote-assist$' })
$block = @('PasswordAuthentication no # remote-assist', 'KbdInteractiveAuthentication no # remote-assist')
Set-Content -Path $cfg -Value ($block + $body) -Encoding ascii
Restart-Service sshd

if (-not (Get-NetFirewallRule -Name $RuleName -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -Name $RuleName -DisplayName 'Remote Assist SSH (TCP 22)' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -Profile Any | Out-Null
}

function Add-Key([string]$path, [bool]$adminFile) {
  $dir = Split-Path $path
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  $lines = @(); if (Test-Path $path) { $lines = @(Get-Content $path) }
  if ($lines -notcontains $PubKey) { Add-Content -Path $path -Value $PubKey -Encoding ascii }
  if ($adminFile) { icacls $path /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F' | Out-Null }
}
Add-Key (Join-Path $SshDir 'administrators_authorized_keys') $true
Add-Key (Join-Path $env:USERPROFILE '.ssh\authorized_keys') $false

# Auto off: a one-shot SYSTEM task runs the disable script later. It also runs
# on battery, and runs as soon as possible if the PC was asleep or off at that time.
# The helper's `ra` moves the task to $IdleHours hours after its latest command, never past the
# hard limit in remote-assist-cap.txt, so a session in use stays on and an idle one goes off.
$autoOff = 'not scheduled'
try {
  $off = Join-Path $SshDir 'remote-assist-disable.ps1'
  Invoke-WebRequest -UseBasicParsing -Uri ($Site + '/win/disable.ps1') -OutFile $off
  $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -File "' + $off + '" "' + $env:USERPROFILE + '"')
  $at = (Get-Date).AddHours($IdleHours)
  $cap = (Get-Date).AddHours($MaxHours)
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
  Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger (New-ScheduledTaskTrigger -Once -At $at) -Settings $settings -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
  Set-Content -Path $DeadlineFile -Value $at.ToString('o') -Encoding ascii
  Set-Content -Path $CapFile -Value $cap.ToString('o') -Encoding ascii
  $autoOff = 'after ' + $IdleHours + ' h without use, by ' + $cap.ToString('yyyy-MM-dd HH:mm') + ' at the latest'
} catch { Write-Host ('Auto off could not be scheduled: ' + $_.Exception.Message) -ForegroundColor Yellow }

$keygen = Join-Path $env:WINDIR 'System32\OpenSSH\ssh-keygen.exe'
$fp = (& $keygen -lf (Join-Path $SshDir 'ssh_host_ed25519_key.pub')) -split ' ' | Select-Object -Index 1
$ips = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' }).IPAddress
Write-Host ''
Write-Host 'Remote Assist SSH is ON (key only, password login off).' -ForegroundColor Green
Write-Host ('  user        : ' + $env:USERNAME)
Write-Host ('  host        : ' + ($ips -join ', '))
Write-Host ('  fingerprint : ' + $fp)
Write-Host ('  auto off    : ' + $autoOff)
# One ready-made `ra check` line per address on the clipboard, so nothing has to be retyped or screenshotted.
$who = $env:USERNAME; if ($who -match ' ') { $who = '"' + $who }
$tail = $(if ($who.StartsWith('"')) { '" ' } else { ' ' }) + $fp
$msg = (@($ips) | ForEach-Object { 'ra check ' + $who + '@' + $_ + $tail }) -join "`r`n"
$copied = $false; try { Set-Clipboard -Value $msg; $copied = $true } catch {}
if ($copied) { Write-Host '  Copied to the clipboard. Paste it into a chat to the person helping you.' -ForegroundColor Green }
else { Write-Host '  Send the user, host and fingerprint lines to the person helping you.' }

# Elevating with another admin account (a standard user typing an admin password)
# makes USERNAME that admin account, not the person at the screen. Say so.
try {
  $console = (Get-CimInstance Win32_ComputerSystem).UserName
  if ($console -and ($console -split '\\')[-1] -ne $env:USERNAME) {
    Write-Host ('  Note: the signed-in user is ' + $console + ', but this ran as ' + $env:USERNAME + '. Login works as ' + $env:USERNAME + '.') -ForegroundColor Yellow
  }
} catch {}
