#!/bin/sh
# Plays the first lessons on a running emulator and keeps pictures and the log.
# An emulator has no graphics chip, so this shows that the app works, never how fast it is.
set -eu
apk=$1
out=$2
app=com.uririnathaniel.deadandinjured
ADB=$(which adb)
adb() { timeout 90 "$ADB" "$@"; }
mkdir -p "$out"
shot() { echo "$(date +%T) $1"; adb exec-out screencap -p > "$out/$1.png" || echo "no picture of $1"; }
finish() { adb logcat -d > "$out/log.txt"; }
trap finish EXIT

adb shell wm size 720x1600
adb shell wm density 300
adb install "$apk"
adb logcat -c
adb shell am start -n "$app/.MainActivity"
sleep 40; shot 1-home
adb shell input keyevent 66
sleep 25; shot 2-lesson
for code in 1234 5678 6782; do
  adb shell input text "$code"
  sleep 3; shot "3-typed-$code"
  adb shell input keyevent 66
  sleep 30; shot "4-after-$code"
done
adb shell pidof "$app"
adb logcat -d -s AndroidRuntime:E > "$out/crashes.txt"
if grep -q "FATAL" "$out/crashes.txt"; then cat "$out/crashes.txt"; exit 1; fi
