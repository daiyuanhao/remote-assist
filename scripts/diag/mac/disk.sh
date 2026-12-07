# Disk: free space, APFS snapshots, largest folders in home and caches
echo "== Volumes"
df -h | awk 'NR==1 || /^\/dev\//'
echo "== Local snapshots"
tmutil listlocalsnapshots / 2>/dev/null | tail -5
echo "== Largest folders in home (top level)"
# Bounded: big homes can take minutes; folders still counting after 90s are skipped.
perl -e 'alarm 90; exec @ARGV' du -sh ~/* ~/.[!.]* 2>/dev/null | sort -rh | head -12
echo "== Common space hogs"
du -sh ~/Library/Caches ~/Library/Logs ~/Downloads ~/.Trash ~/Library/Developer ~/Library/Containers 2>/dev/null | sort -rh
