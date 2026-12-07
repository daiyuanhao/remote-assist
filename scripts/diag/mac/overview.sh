# System snapshot: macOS, uptime, CPU/RAM, disks, top processes, recent crashes
echo "== System"
echo "$(sw_vers -productName) $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m)"
echo "Model     : $(sysctl -n hw.model) $(sysctl -n machdep.cpu.brand_string 2>/dev/null)"
echo "Uptime    :$(uptime | sed 's/.*up/ up/')"
echo "RAM       : $(( $(sysctl -n hw.memsize) / 1073741824 )) GB; pressure: $(memory_pressure 2>/dev/null | awk -F': ' '/free percentage/{print $2" free"}')"
echo "Swap      : $(sysctl -n vm.swapusage)"
echo "== Disks"
df -h / /System/Volumes/Data 2>/dev/null
echo "== Top processes by CPU"
ps -Ao pcpu=,rss=,ucomm= -r | head -10 | awk '{c=$1; m=$2; $1=$2=""; printf "%5s%% %7.0f MB %s\n",c,m/1024,$0}'
echo "== Crash reports in the last 3 days"
find ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports -type f -mtime -3 2>/dev/null | sed 's#.*/##' | sort | tail -15
