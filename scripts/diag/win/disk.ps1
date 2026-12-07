# Disk: free space, largest folders in the user profile and temp, disk health
"== Volumes"
Get-Volume | Where-Object DriveLetter | ForEach-Object { "{0}: {1,-8} {2,7:N1} GB free of {3,7:N1} GB  health={4}" -f $_.DriveLetter, $_.FileSystem, ($_.SizeRemaining/1GB), ($_.Size/1GB), $_.HealthStatus }
"== Physical disks"
Get-PhysicalDisk -ErrorAction SilentlyContinue | ForEach-Object { "{0} {1} {2:N0} GB health={3} status={4}" -f $_.FriendlyName, $_.MediaType, ($_.Size/1GB), $_.HealthStatus, $_.OperationalStatus }
function Size($p) { (Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum }
"== Common space hogs"
foreach ($p in $env:TEMP, "$env:WINDIR\Temp", "$env:WINDIR\SoftwareDistribution\Download", "$env:LOCALAPPDATA\CrashDumps", "$env:USERPROFILE\Downloads", "C:\`$Recycle.Bin") {
  if (Test-Path -LiteralPath $p) { "{0,8:N2} GB  {1}" -f ((Size $p)/1GB), $p }
}
"== Largest folders in the user profile (top level)"
Get-ChildItem -LiteralPath $env:USERPROFILE -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ N = $_.FullName; S = Size $_.FullName } } |
  Sort-Object S -Descending | Select-Object -First 10 | ForEach-Object { "{0,8:N2} GB  {1}" -f ($_.S/1GB), $_.N }
