# Slowness: load, memory pressure, top CPU/RAM, thermal, Spotlight, login items
echo "== Load: $(sysctl -n vm.loadavg)  cores: $(sysctl -n hw.ncpu)"
echo "== Memory"; memory_pressure 2>/dev/null | tail -4; sysctl -n vm.swapusage
echo "== Top CPU (sampled)"; top -l 2 -n 8 -o cpu -stats pid,cpu,mem,command 2>/dev/null | awk '/^PID/{n++} n==2'
echo "== Top memory"; ps -Ao rss=,ucomm= -m | head -8 | awk '{m=$1; $1=""; printf "%7.0f MB %s\n",m/1024,$0}'
echo "== Thermal"; pmset -g therm 2>/dev/null | grep -v '^$'
echo "== Spotlight indexing"; pgrep -lf mds_stores >/dev/null && ps -Ao pcpu,comm | grep -E 'mds|mdworker' | sort -rn | head -3
echo "== Login items / launch agents"; ls ~/Library/LaunchAgents /Library/LaunchAgents 2>/dev/null
