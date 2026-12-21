# Remote Assist - reach this PC from another network through a Pinggy TCP tunnel.
# Run elevated AFTER enable.ps1:  irm https://daiyuanhao.github.io/remote-assist/win/tunnel.ps1 | iex
# Safety: refuses unless Remote Assist SSH is on (key only, password off, auto-off set).
# The tunnel stops when this window is closed, when SSH is turned off, or at auto-off time.
# Pinggy drops a free tunnel after 60 minutes and the next one gets a new address. To keep the
# helper connected, a second tunnel is opened every 30 minutes while the previous one still works,
# and its address is written to ProgramData\ssh\remote-assist-tunnel.txt, where the helper's `ra` reads it.
$ErrorActionPreference = 'Stop'
$SshDir = Join-Path $env:ProgramData 'ssh'
$TaskName = 'RemoteAssist-AutoOff'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Host 'Run as administrator (Win+R, paste, Ctrl+Shift+Enter).' -ForegroundColor Red; return }

function Test-Ready {
  $svc = Get-Service sshd -ErrorAction SilentlyContinue
  if (-not $svc -or $svc.Status -ne 'Running') { return $false }
  $cfg = Join-Path $SshDir 'sshd_config'
  if (-not (Test-Path $cfg) -or -not (Select-String -Path $cfg -SimpleMatch -Quiet 'PasswordAuthentication no # remote-assist')) { return $false }
  return [bool](Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue)
}
if (-not (Test-Ready)) {
  Write-Host 'Remote Assist SSH is not on. Run the enable command first, then this one.' -ForegroundColor Red
  return
}

$ssh = Join-Path $env:WINDIR 'System32\OpenSSH\ssh.exe'
$keygen = Join-Path $env:WINDIR 'System32\OpenSSH\ssh-keygen.exe'
if (-not (Test-Path $ssh)) { Write-Host 'OpenSSH client (ssh.exe) is missing on this PC.' -ForegroundColor Red; return }
$fp = (& $keygen -lf (Join-Path $SshDir 'ssh_host_ed25519_key.pub')) -split ' ' | Select-Object -Index 1

# Pinggy only accepts publickey (any key). Use a throwaway key so no personal key is offered.
$tkey = Join-Path $SshDir 'remote-assist-tunnel_key'
if (-not (Test-Path $tkey)) { & $keygen -q -t ed25519 -N '""' -C remote-assist-tunnel -f $tkey | Out-Null }
icacls $tkey /inheritance:r /grant ($env:USERNAME + ':F') /grant 'SYSTEM:F' /grant 'Administrators:F' | Out-Null

$Rotate = 1800
$state = Join-Path $SshDir 'remote-assist-tunnel.txt'
$logDir = Join-Path $env:TEMP ('remote-assist-tunnel-' + $PID)
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$sshArgs = '-n -T -p 443 -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o IdentitiesOnly=yes -i "' + $tkey + '" -o ConnectTimeout=15 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes -R0:localhost:22 tcp@a.pinggy.io'
$noise = 'post-quantum|store now, decrypt later|may need to be upgraded|openssh.com/pq|Permanently added'
function Test-Alive($p) { return [bool]($p -and -not $p.HasExited) }
# Put a ready-made `ra check` line on the clipboard; true if that worked.
function Copy-Line($addr) {
  try { Set-Clipboard -Value ('ra check ' + $env:USERNAME + '@' + $addr + ' ' + $fp); return $true } catch { return $false }
}
function Write-Lines($addr) {
  Write-Host ('  user        : ' + $env:USERNAME)
  Write-Host ('  host        : ' + $addr)
  Write-Host ('  fingerprint : ' + $fp)
}
$cur = $null; $old = $null; $pend = $null; $n = 0; $fails = 0
$upAt = [datetime]::MinValue; $nextTry = [datetime]::MinValue

$ErrorActionPreference = 'Continue'
Write-Host 'Opening tunnel... keep this window open. Close it to stop the tunnel.'
try {
  while (Test-Ready) {
    $now = Get-Date
    if ($pend) {
      $log = Join-Path $logDir "$n"
      $text = @(Get-Content -Path ($log + '.out'), ($log + '.err') -ErrorAction SilentlyContinue)
      $hit = $text | Where-Object { "$_" -match 'tcp://[^\s:]+:\d+' } | Select-Object -First 1
      if ($hit -and "$hit" -match 'tcp://([^\s:]+):(\d+)') {
        $addr = $Matches[1] + ':' + $Matches[2]
        Write-Host ''
        if ($n -eq 1) {
          Write-Host 'Remote Assist tunnel is ON.' -ForegroundColor Green
          Write-Lines $addr
          if (Copy-Line $addr) { Write-Host '  Copied to the clipboard. Paste it into a chat to the person helping you.' -ForegroundColor Green }
          else { Write-Host '  Send these three lines to the person helping you.' }
          Write-Host '  Keep this window open: the address renews itself and the helper follows it.'
        } elseif (Test-Alive $cur) {
          Write-Host ('Tunnel address renewed at ' + $now.ToString('HH:mm') + '. The helper follows it automatically; nothing to send.') -ForegroundColor Green
          Write-Lines $addr
        } else {
          Write-Host 'The tunnel was interrupted. Send these three lines to the person helping you again.' -ForegroundColor Yellow
          Write-Lines $addr
          if (Copy-Line $addr) { Write-Host '  Copied to the clipboard again. Paste it into the chat.' -ForegroundColor Green }
        }
        if (Test-Alive $old) { Stop-Process -Id $old.Id -Force -ErrorAction SilentlyContinue }
        $old = $cur; $cur = $pend; $pend = $null; $upAt = $now; $fails = 0
        Set-Content -Path $state -Value $addr -Encoding ascii
      } elseif ($pend.HasExited) {
        $text | Where-Object { "$_" -notmatch $noise } | ForEach-Object { Write-Host ('  [ssh] ' + "$_") -ForegroundColor DarkGray }
        $pend = $null; $fails++
        $wait = [Math]::Min(300, 5 * [Math]::Pow(2, [Math]::Min($fails, 7) - 1))
        $nextTry = $now.AddSeconds($wait)
        if (Test-Alive $cur) { Write-Host ("Could not open the next tunnel yet; the current address still works. Retrying in $wait s.") -ForegroundColor Yellow }
        else { Write-Host ("Tunnel closed. Reconnecting in $wait s (the address will change)...") -ForegroundColor Yellow }
      }
    } elseif ($now -ge $nextTry -and (-not (Test-Alive $cur) -or ($now - $upAt).TotalSeconds -ge $Rotate)) {
      $n++
      $log = Join-Path $logDir "$n"
      $pend = Start-Process -FilePath $ssh -ArgumentList $sshArgs -NoNewWindow -PassThru -RedirectStandardOutput ($log + '.out') -RedirectStandardError ($log + '.err')
    }
    Start-Sleep -Seconds 3
  }
} finally {
  foreach ($p in @($cur, $old, $pend)) { if (Test-Alive $p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
  Remove-Item -Path $logDir -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -Path $state -Force -ErrorAction SilentlyContinue
}
Write-Host 'Remote Assist tunnel is OFF.' -ForegroundColor Green
