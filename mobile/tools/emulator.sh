#!/bin/sh
# Plays the first lessons on a running emulator and keeps pictures and the log.
# An emulator has no graphics chip, so this shows that the app works, never how fast it is.
set -eu
apk=$1
out=$2
bootcamp=$3 # how far down the Boot camp button is, which differs with the system's bars
app=com.uririnathaniel.deadandinjured
ADB=$(which adb)
adb() { timeout 90 "$ADB" "$@"; }
mkdir -p "$out"
logger=
shot() { echo "$(date +%T) $1"; adb exec-out screencap -p > "$out/$1.png" || echo "no picture of $1"; }
finish() {
  kill "$logger" 2>/dev/null || true
  grep -E "flutter|Impeller|AndroidRuntime|DEBUG  |lowmemorykiller|ANR in" "$out/log.txt" | tail -60 || true
  free -m
  sudo dmesg | tail -15 || true
}
trap finish EXIT

adb shell wm size 720x1600
adb shell wm density 300
adb install "$apk"
adb logcat -c
# Written as it happens, because the log is lost if the emulator itself dies.
"$ADB" logcat > "$out/log.txt" 2>&1 &
logger=$!
adb shell am start -n "$app/.MainActivity"
for i in 1 2 3 4 5 6 7 8; do sleep 8; shot "0-start-$i"; done
shot 1-home
adb shell input tap 360 "$bootcamp"
sleep 8; shot 2-lesson-a; sleep 12; shot 2-lesson-b
for code in 1234 5678 6782; do
  adb shell input text "$code"
  sleep 3; shot "3-typed-$code"
  adb shell input keyevent 66
  sleep 30; shot "4-after-$code"
done
adb shell pidof "$app"
# The fourth lesson only starts once the first three codes have been fired.
grep -q "lesson 4" "$out/log.txt" || { echo "The lessons were not played."; exit 1; }
if grep -q "FATAL EXCEPTION\|Fatal signal" "$out/log.txt"; then exit 1; fi
