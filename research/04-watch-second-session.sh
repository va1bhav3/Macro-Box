#!/bin/zsh
# Logs CPU/memory of Roblox and the macro running in a second user's session every 10 s
# for up to 40 minutes, plus which user owns the console (docs/RESEARCH.md, section 6).
# Usage: zsh 04-watch-second-session.sh <user> [logfile]
MACRO_USER=${1:?usage: 04-watch-second-session.sh <user> [logfile]}
OUT=${2:-$HOME/watch-second-session.log}
end=$((SECONDS+2400))
while (( SECONDS < end )); do
  ts=$(date +%H:%M:%S)
  console=$(stat -f %Su /dev/console)
  procs=$(ps -U "$MACRO_USER" -o pid=,%cpu=,rss=,comm= | grep -E 'RobloxPlayer$|Revolution Macro$|VDPreview$' | awk '{n=$NF; sub(/.*\//,"",n); printf "%s cpu=%s%% mem=%dMB; ", n, $2, $3/1024}')
  free=$(memory_pressure | awk -F': ' '/free percentage/{print $2}')
  echo "$ts console=$console free=$free | $procs" >> "$OUT"
  sleep 10
done
