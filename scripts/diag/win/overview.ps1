# System snapshot: OS, uptime, CPU/RAM, disks, pending reboot, top processes, recent errors
$os = Get-CimInstance Win32_OperatingSystem; $cs = Get-CimInstance Win32_ComputerSystem
"== System"
"{0} {1} build {2} ({3})" -f $os.Caption, $os.OSArchitecture, $os.BuildNumber, $os.Version
"Computer  : {0}  {1} {2}" -f $cs.Name, $cs.Manufacturer, $cs.Model
"Signed in : {0}" -f $cs.UserName
"Uptime    : {0:%d}d {0:hh}h{0:mm}m (boot {1})" -f ((Get-Date) - $os.LastBootUpTime), $os.LastBootUpTime
"CPU       : {0} ({1}% load)" -f (Get-CimInstance Win32_Processor | Select-Object -First 1).Name.Trim(), (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average
"RAM       : {0:N1} GB free of {1:N1} GB" -f ($os.FreePhysicalMemory/1MB), ($os.TotalVisibleMemorySize/1MB)
"== Disks"
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object { "{0} {1,7:N1} GB free of {2,7:N1} GB ({3:P0} free)" -f $_.DeviceID, ($_.FreeSpace/1GB), ($_.Size/1GB), ($_.FreeSpace/[math]::Max($_.Size,1)) }
"== Pending reboot"
$pr = @()
if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pr += 'WindowsUpdate' }
if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $pr += 'CBS' }
if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue)) { $pr += 'PendingFileRename' }
if ($pr) { "YES: " + ($pr -join ', ') } else { "no" }
"== Top processes by memory"
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 10 | ForEach-Object { "{0,8:N0} MB  {1,8:N1}s CPU  {2}" -f ($_.WorkingSet64/1MB), $_.CPU, $_.ProcessName }
"== Errors in the last 24h (System + Application, top sources)"
Get-WinEvent -FilterHashtable @{LogName='System','Application'; Level=1,2; StartTime=(Get-Date).AddDays(-1)} -ErrorAction SilentlyContinue |
  Group-Object ProviderName | Sort-Object Count -Descending | Select-Object -First 8 |
  ForEach-Object { "{0,4}x {1}: {2}" -f $_.Count, $_.Name, (($_.Group[0].Message -split "`n")[0]).Trim() }
