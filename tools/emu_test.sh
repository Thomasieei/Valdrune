#!/bin/bash
# Lot 1 : revue du catalogue de bâtiments (mode autotest).
set -x
mkdir -p emu/controle
P=fr.thomas.royaumes
D=/sdcard/Android/data/$P/files
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r out/test.apk
curl -s -m 20 -X POST "https://xtbolgcxyegdwpvpcupc.supabase.co/auth/v1/signup" -H "apikey: sb_publishable_u2uC7CQjQ9YyMXF7Y89G8Q_Np6xKSk4" -H "Content-Type: application/json" -d '{"data":{"jeu":"test"}}' | head -c 200 > emu/curl_test.txt; echo >> emu/curl_test.txt
adb shell svc wifi enable; adb shell svc data enable; adb shell settings put global airplane_mode_on 0; sleep 5
adb shell ping -c 2 8.8.8.8 >> emu/curl_test.txt 2>&1
adb shell ping -c 2 xtbolgcxyegdwpvpcupc.supabase.co >> emu/curl_test.txt 2>&1
adb shell mkdir -p $D && adb shell touch $D/autotest
adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
cap() { adb exec-out screencap -p > "emu/$1.png"; }
sleep 15; cap 00_chargement
for v in remparts boutique_une boutique_gemmes boutique_apparence boutique_passe conquete toits_bleus raid; do
  for i in $(seq 1 90); do adb logcat -d | grep -q "AUTOTEST vue $v" && break; sleep 4; done
  sleep 25; cap "vue_$v"
done
adb logcat -d > emu/logcat_full.txt
grep -E "PERF |AUTOTEST" emu/logcat_full.txt | tail -60 > emu/fps.txt
grep -iE "godot|SCRIPT ERROR|FATAL|crash|ANR" emu/logcat_full.txt | tail -400 > emu/logcat_godot.txt
adb shell pidof $P > emu/pid.txt || echo "APP MORTE" > emu/pid.txt
true
