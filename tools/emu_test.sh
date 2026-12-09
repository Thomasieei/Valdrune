#!/bin/bash
# Lot 1 : revue du catalogue de bâtiments (mode autotest).
set -x
mkdir -p emu/controle
P=fr.thomas.royaumes
D=/sdcard/Android/data/$P/files
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r out/test.apk
bash tools/api_test.sh > emu/api.txt 2>&1
for f in me cat opp top; do adb push emu/mock_$f.json $D/mock_$f.json || (sleep 2; adb push emu/mock_$f.json $D/mock_$f.json); done; adb shell ls -l $D
adb shell mkdir -p $D && adb shell touch $D/autotest
adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
cap() { adb exec-out screencap -p > "emu/$1.png"; }
sleep 15; cap 00_chargement
for v in remparts boutique_une boutique_gemmes boutique_apparence boutique_passe boutique_classement conquete toits_bleus raid; do
  for i in $(seq 1 90); do adb logcat -d | grep -q "AUTOTEST vue $v" && break; sleep 4; done
  sleep 25; cap "vue_$v"
done
adb logcat -d > emu/logcat_full.txt
grep -E "PERF |AUTOTEST" emu/logcat_full.txt | tail -60 > emu/fps.txt
grep -iE "godot|SCRIPT ERROR|FATAL|crash|ANR" emu/logcat_full.txt | tail -400 > emu/logcat_godot.txt
adb shell pidof $P > emu/pid.txt || echo "APP MORTE" > emu/pid.txt
true
