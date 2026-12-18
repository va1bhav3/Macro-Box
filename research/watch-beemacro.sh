#!/bin/zsh
# Logs CPU/memory of beemacro's Roblox + Revolution every 10s for up to 40 min, plus who owns the console.
OUT=~/Desktop/bss-kit/watch-beemacro.log
end=$((SECONDS+2400))
while (( SECONDS < end )); do
  ts=$(date +%H:%M:%S)
  console=$(stat -f %Su /dev/console)
  procs=$(ps -U beemacro -o pid=,%cpu=,rss=,comm= | grep -E 'RobloxPlayer$|Revolution Macro$|VDPreview$' | awk '{n=$NF; sub(/.*\//,"",n); printf "%s cpu=%s%% mem=%dMB; ", n, $2, $3/1024}')
  free=$(memory_pressure | awk -F': ' '/free percentage/{print $2}')
  echo "$ts console=$console free=$free | $procs" >> $OUT
  sleep 10
done
