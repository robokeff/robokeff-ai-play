#!/bin/sh
# מתקין את האפליקציה באמולטור, פותח אותה ובודק שהיא לא קורסת.
set -x
PKG=il.co.robokeff.robokeff_ai_play
adb install -r -g app.apk
adb logcat -c
adb shell am start -W -n $PKG/.MainActivity
sleep 25
adb exec-out screencap -p > screen.png
adb logcat -d > logcat.txt
grep -E "FATAL EXCEPTION|AndroidRuntime|E flutter|Unhandled Exception|UnsatisfiedLink|ClassNotFound" logcat.txt | head -60 > crash.txt
if adb shell pidof $PKG >/dev/null; then echo "APP_ALIVE" | tee result.txt; else echo "APP_DIED" | tee result.txt; fi
