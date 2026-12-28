#!/bin/sh
# Plays the whole test on the running emulator and keeps what it shows. An emulator draws without a
# graphics chip, so this checks that the app works and looks right, never how fast it is.
set -eu
apk=$1
out=$2
app=local.deadandinjured.speedtest
mkdir -p "$out"

adb shell wm size 720x1600
adb shell wm density 280
adb install "$apk"
adb logcat -c
adb shell am start -W -n "$app/.MainActivity" | tee "$out/start.txt"
sleep 15
adb exec-out screencap -p > "$out/00_start.png"
adb shell am force-stop "$app"
adb shell am start -W -n "$app/.MainActivity" --ez auto true
i=1
while [ "$i" -le 160 ]; do
  sleep 2
  adb exec-out screencap -p > "$out/$(printf '%03d' "$i").png"
  adb logcat -d -s flutter:V AndroidRuntime:E > "$out/log.txt"
  if grep -q "SPEEDTEST end" "$out/log.txt"; then break; fi
  i=$((i + 1))
done
sleep 2
adb exec-out screencap -p > "$out/99_results.png"
adb logcat -d > "$out/full_log.txt"
cat "$out/log.txt"
grep -q "SPEEDTEST end" "$out/log.txt"
