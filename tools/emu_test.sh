#!/bin/bash
# Scénario Royaumes sur téléphone émulé : chargement, vue de base, déplacement, vue d'ensemble, +200 soldats.
set -x
mkdir -p emu
P=fr.thomas.royaumes
adb shell settings put global hide_error_dialogs 1
adb shell settings put secure immersive_mode_confirmations confirmed
adb install -r out/test.apk
adb shell wm size > emu/screen.txt
adb logcat -c
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
sleep 15; adb exec-out screencap -p > emu/00_chargement.png
for i in $(seq 1 40); do adb logcat -d | grep -q "PERF.*unites=[1-9]" && break; sleep 5; done
sleep 15
cap() { adb exec-out screencap -p > "emu/$1.png"; }
cap 01_base_bleue
# écran 2400x1080, viewport virtuel 1600x720 → facteur 1.5
adb shell screenrecord --time-limit 14 /sdcard/v1.mp4 &
REC=$!
sleep 1
adb shell input swipe 1300 500 700 650 2500; sleep 2
adb shell input swipe 1400 400 900 700 2500; sleep 2
cap 02_vers_le_centre
adb shell input swipe 600 700 1500 400 2500; sleep 3
wait $REC; adb pull /sdcard/v1.mp4 emu/video_deplacement.mp4
adb shell input tap 2295 168; sleep 20; cap 03_vue_ensemble
adb shell input tap 2130 168; sleep 25; cap 04_1000_soldats
adb shell input tap 2295 168; sleep 20; cap 05_retour_zoom
adb shell input tap 1200 990; sleep 1; cap 06_barre_bas
mkdir -p emu/controle
adb pull /sdcard/Android/data/$P/files/controle/. emu/controle/ || true
ls -la emu/controle
adb logcat -d > emu/logcat_full.txt
grep -E "PERF " emu/logcat_full.txt | tail -40 > emu/fps.txt
grep -iE "godot|SCRIPT ERROR|FATAL|crash|ANR" emu/logcat_full.txt | tail -400 > emu/logcat_godot.txt
adb shell dumpsys meminfo $P | head -40 > emu/memoire.txt
adb shell pidof $P > emu/pid.txt || echo "APP MORTE" > emu/pid.txt
true
