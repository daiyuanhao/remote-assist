# Printing: printers, queues, drivers, spooler, recent PrintService errors, pending reboot
"== Spooler: " + (Get-Service Spooler).Status
"== Printers"
Get-CimInstance Win32_Printer | ForEach-Object { "{0} | default={1} | port={2} | driver={3} | status={4} | error={5}" -f $_.Name, $_.Default, $_.PortName, $_.DriverName, $_.PrinterStatus, $_.DetectedErrorState }
"== Jobs"
Get-Printer | ForEach-Object { $p = $_.Name; Get-PrintJob -PrinterName $p -ErrorAction SilentlyContinue | ForEach-Object { "{0}: #{1} {2} {3} pages={4}" -f $p, $_.Id, $_.DocumentName, $_.JobStatus, $_.TotalPages } }
"== Drivers"
Get-PrinterDriver | ForEach-Object { "{0} ({1}) {2}" -f $_.Name, $_.PrinterEnvironment, $_.DriverVersion }
"== USB printers / imaging devices"
Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Class -in 'Printer','PrintQueue','USB','Image' -and $_.FriendlyName -notmatch 'Root Hub|Host Controller|Composite' } | ForEach-Object { "{0,-10} {1,-6} {2}" -f $_.Class, $_.Status, $_.FriendlyName }
"== PrintService/Admin last 20"
Get-WinEvent -LogName Microsoft-Windows-PrintService/Admin -MaxEvents 20 -ErrorAction SilentlyContinue | ForEach-Object { "{0:MM-dd HH:mm} {1} {2}" -f $_.TimeCreated, $_.Id, (($_.Message -split "`n")[0]).Trim() }
"== Pending reboot: " + $(if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { 'YES' } else { 'no' })
