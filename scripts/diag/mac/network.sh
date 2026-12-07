# Network: interfaces, IPs, DNS, gateway, proxy, connectivity tests
echo "== Interfaces"
for i in $(ifconfig -l); do a=$(ipconfig getifaddr "$i" 2>/dev/null) && echo "$i $a"; done
echo "Wi-Fi: $(networksetup -getairportnetwork en0 2>/dev/null)"
echo "== Gateway / DNS"
route -n get default 2>/dev/null | awk '/gateway|interface/'
scutil --dns | awk '/nameserver\[/{print $3}' | sort -u | paste -sd' ' - | sed 's/^/DNS: /'
echo "== Proxy"
scutil --proxy | grep -E 'Enable|Proxy|Port|PAC' | grep -v ': 0$' | sed 's/^ */  /'
gw=$(route -n get default 2>/dev/null | awk '/gateway/{print $2}')
echo "== Tests"
for t in $gw 223.5.5.5 www.baidu.com; do printf 'ping %-16s %s\n' "$t" "$(ping -c 2 -t 4 "$t" 2>/dev/null | awk -F/ '/round-trip/{print "ok "$5" ms"}' | grep . || echo FAIL)"; done
for n in www.baidu.com github.com; do printf 'dns  %-16s %s\n' "$n" "$(dscacheutil -q host -a name "$n" | awk '/ip_address/{print $2}' | head -2 | paste -sd, - | grep . || echo FAIL)"; done
for u in https://www.baidu.com https://github.com; do printf 'https %-22s %s\n' "$u" "$(curl -sS -o /dev/null -m 10 -w '%{http_code} in %{time_total}s' "$u" 2>&1)"; done
