# Printing: queues, jobs, drivers/PPD, USB devices, recent CUPS errors
echo "== Queues"; lpstat -t 2>&1 | head -40
echo "== Default: $(lpstat -d 2>&1)"
echo "== Queue details"
for q in $(lpstat -e 2>/dev/null); do echo "-- $q"; lpoptions -p "$q" 2>/dev/null | grep -oE "(device-uri|printer-make-and-model|printer-state|printer-state-reasons)=('[^']*'|[^ ]*)" | sed 's/^/  /'; done
echo "== USB printers"
system_profiler SPUSBDataType 2>/dev/null | grep -iB2 -A6 'print' | grep -E '^\s+[A-Za-z].*:$|Vendor|Product ID' | head -20
echo "== CUPS errors (last 30 lines)"
tail -30 /var/log/cups/error_log 2>/dev/null || log show --last 1h --style compact --predicate 'process == "cupsd"' 2>/dev/null | tail -30
