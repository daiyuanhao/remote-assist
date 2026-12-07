# Slowness: CPU/RAM/disk pressure now, top consumers, startup items, AV scans, thermal
"== Pressure (3 samples)"
1..3 | ForEach-Object {
  $c = Get-Counter '\Processor(_Total)\% Processor Time', '\Memory\Available MBytes', '\PhysicalDisk(_Total)\% Disk Time', '\Memory\Pages/sec' -ErrorAction SilentlyContinue
  "cpu {0,5:N1}%  free {1,6:N0} MB  disk {2,5:N1}%  pages/s {3,6:N0}" -f $c.CounterSamples[0].CookedValue, $c.CounterSamples[1].CookedValue, $c.CounterSamples[2].CookedValue, $c.CounterSamples[3].CookedValue
}
"== Top CPU (per process, sampled 2s)"
$a = Get-Process | Select-Object Id, ProcessName, CPU; Start-Sleep 2; $b = Get-Process | Select-Object Id, ProcessName, CPU
$b | ForEach-Object { $p = $_; $o = $a | Where-Object Id -eq $p.Id; [pscustomobject]@{ N = $p.ProcessName; D = ($p.CPU - $o.CPU) } } |
  Sort-Object D -Descending | Select-Object -First 8 | ForEach-Object { "{0,6:N2}s  {1}" -f $_.D, $_.N }
"== Startup items"
Get-CimInstance Win32_StartupCommand | ForEach-Object { "{0} | {1}" -f $_.Name, $_.Command }
"== Defender"
try { $m = Get-MpComputerStatus; "realtime={0} lastQuick={1} lastFull={2}" -f $m.RealTimeProtectionEnabled, $m.QuickScanEndTime, $m.FullScanEndTime } catch { "n/a" }
"== Power plan: " + ((powercfg /getactivescheme) -join ' ')
