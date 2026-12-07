# Windows Update: recent installs and failures, service state, pending reboot
"== Services"
'wuauserv', 'BITS', 'UsoSvc' | ForEach-Object { $s = Get-Service $_ -ErrorAction SilentlyContinue; if ($s) { "{0,-9} {1} / {2}" -f $s.Name, $s.Status, $s.StartType } }
"== Last 15 updates"
Get-HotFix | Sort-Object InstalledOn -Descending -ErrorAction SilentlyContinue | Select-Object -First 15 | ForEach-Object { "{0:yyyy-MM-dd} {1} {2}" -f $_.InstalledOn, $_.HotFixID, $_.Description }
"== Update events last 14 days (failures first)"
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WindowsUpdateClient'; StartTime=(Get-Date).AddDays(-14)} -ErrorAction SilentlyContinue |
  Sort-Object @{e={$_.Id -ne 20}}, TimeCreated -Descending | Select-Object -First 15 | ForEach-Object { "{0:MM-dd HH:mm} {1} {2}" -f $_.TimeCreated, $_.Id, (($_.Message -split "`n")[0]).Trim() }
"== Pending reboot: " + $(if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { 'YES' } else { 'no' })
