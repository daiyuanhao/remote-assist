# Network: adapters, IPs, DNS, gateway, proxy, connectivity tests
"== Adapters"
Get-NetAdapter | Where-Object Status -ne 'Not Present' | ForEach-Object { "{0,-28} {1,-12} {2} {3}" -f $_.Name, $_.Status, $_.LinkSpeed, $_.InterfaceDescription }
"== IP config"
Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' } | ForEach-Object {
  "{0}: IP {1}  GW {2}  DNS {3}" -f $_.InterfaceAlias, ($_.IPv4Address.IPAddress -join ','), ($_.IPv4DefaultGateway.NextHop -join ','), ($_.DNSServer | Where-Object AddressFamily -eq 2 | ForEach-Object { $_.ServerAddresses -join ',' })
}
"== Proxy"
$ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
"User proxy: enabled={0} server={1} pac={2}" -f $ie.ProxyEnable, $ie.ProxyServer, $ie.AutoConfigURL
"WinHTTP   : " + ((netsh winhttp show proxy) -join ' ' -replace '\s+', ' ').Trim()
"== Tests"
$gw = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1).NextHop
foreach ($t in @($gw, '223.5.5.5', 'www.baidu.com') | Where-Object { $_ }) {
  $r = Test-Connection -ComputerName $t -Count 2 -ErrorAction SilentlyContinue
  "ping {0,-16} {1}" -f $t, $(if ($r) { "ok " + [int]($r | Measure-Object ResponseTime -Average).Average + " ms" } else { "FAIL" })
}
foreach ($n in 'www.baidu.com', 'github.com') { try { "dns  {0,-16} {1}" -f $n, ((Resolve-DnsName $n -Type A -ErrorAction Stop | Where-Object IPAddress | Select-Object -First 2).IPAddress -join ',') } catch { "dns  {0,-16} FAIL {1}" -f $n, $_.Exception.Message } }
foreach ($u in 'https://www.baidu.com', 'https://github.com') {
  try { $sw = [Diagnostics.Stopwatch]::StartNew(); $r = Invoke-WebRequest -UseBasicParsing -Uri $u -TimeoutSec 10 -Method Head; "https {0,-22} {1} in {2} ms" -f $u, $r.StatusCode, $sw.ElapsedMilliseconds }
  catch { "https {0,-22} FAIL {1}" -f $u, $_.Exception.Message }
}
