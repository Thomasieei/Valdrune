#!/bin/bash
# Scénario Royaumes : chantier posé automatiquement (mode autotest), progression de la construction, ordre de coupe, menu Village.
set -x
mkdir -p emu/controle
P=fr.thomas.royaumes
D=/sdcard/Android/data/$P/files
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r out/test.apk
adb shell mkdir -p $D && adb shell touch $D/autotest
adb shell ls -la $D
adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
cap() { adb exec-out screencap -p > "emu/$1.png"; }
sleep 15; cap 00_chargement
for i in $(seq 1 60); do adb logcat -d | grep -q "AUTOTEST menu" && break; sleep 5; done
sleep 6; cap 00_menu_village
for i in $(seq 1 60); do adb logcat -d | grep -q "AUTOTEST chantier" && break; sleep 5; done
sleep 4; cap 01_chantier_debut
for i in $(seq 1 40); do adb logcat -d | grep -q "AUTOTEST menu caserne" && break; sleep 5; done
sleep 4; cap 01b_menu_caserne
for i in $(seq 1 60); do [ "$(adb logcat -d | grep -c 'AUTOTEST soldat forme')" -ge 2 ] && break; sleep 5; done
sleep 8; cap 01c_soldats_formes
adb shell screenrecord --time-limit 15 /sdcard/v1.mp4 &
REC=$!
sleep 16; wait $REC; adb pull /sdcard/v1.mp4 emu/video_chantier.mp4
cap 02_chantier_20s
sleep 25; cap 03_chantier_45s
# écran 2400x1080 / viewport 1600x720 → x1.5 ; médaillon Village centré en (504, 627)
sleep 40; cap 05_chantier_90s
for i in $(seq 1 80); do adb logcat -d | grep -q "AUTOTEST tournee arret" && break; sleep 5; done
sleep 3; cap 06_tournee_1
adb shell screenrecord --time-limit 15 /sdcard/v2.mp4 &
REC=$!
sleep 16; wait $REC; adb pull /sdcard/v2.mp4 emu/video_tournee.mp4
cap 07_tournee_2
sleep 20; cap 08_tournee_3
for i in $(seq 1 60); do adb logcat -d | grep -q "AUTOTEST jour .* bilan" && break; sleep 5; done
sleep 3; cap 09_bilan
for i in $(seq 1 60); do adb logcat -d | grep -q "AUTOTEST nuit jour 2" && break; sleep 5; done
sleep 6; cap 10_nuit
adb pull $D/controle/. emu/controle/ || true
adb logcat -d > emu/logcat_full.txt
grep -E "PERF |AUTOTEST" emu/logcat_full.txt | tail -60 > emu/fps.txt
grep -iE "godot|SCRIPT ERROR|FATAL|crash|ANR" emu/logcat_full.txt | tail -400 > emu/logcat_godot.txt
adb shell pidof $P > emu/pid.txt || echo "APP MORTE" > emu/pid.txt
true
