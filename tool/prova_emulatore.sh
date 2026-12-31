#!/bin/bash
# Usato dal flusso "Prova su emulatore"
set -u
mkdir -p prova; adb install -r build/app/outputs/flutter-apk/app-debug.apk
rm -f /tmp/turno*; echo prova > /tmp/turno1.xrz; adb push /tmp/turno1.xrz /sdcard/Download/
adb logcat -c; adb shell am start -n racing.sim2track.app/.MainActivity
shot() { adb exec-out screencap -p > "prova/$1.png"; }
at() { for i in $(seq 1 150); do adb logcat -d | grep -q "PROVA $1" && return; sleep 1; done; echo "manca $1"; }
# tocca l'elemento con quel testo; la pagina web compare nell'elenco solo dopo qualche tentativo
tap() { for t in 1 2 3 4; do
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml prova/u.xml >/dev/null 2>&1
  P=$(python3 tool/trova.py "$1"); [ -n "$P" ] && { adb shell input tap $P; echo "tocco $1: $P"; return; }; sleep 1
  done; echo "non trovato: $1"; cp prova/u.xml "prova/manca_${1//[^A-Za-z]/}.xml"; }
at accesso; sleep 22; shot 01_accesso; tap 'widget.EditText'; sleep 4; adb shell input text pilota; sleep 2; shot 02_tastiera
adb shell input keyevent 4; sleep 3; shot 03_indietro_chiude_tastiera; adb shell input keyevent 4; sleep 3; shot 04_indietro_va_a_box
at gare; sleep 14; shot 05_gare
at indietro; sleep 9; shot 06_indietro
at comandi; sleep 5; tap '^Prova$'; sleep 3; shot 07_conferma; tap '^(Conferma|CONFERMA)$'; sleep 2; shot 08_confermato
tap 'Asciutto'; sleep 3; shot 09_menu; tap 'Bagnato'; sleep 2; shot 10_menu_scelto
tap 'Esterno'; sleep 8; shot 11_esterno; adb shell am start -n racing.sim2track.app/.MainActivity; sleep 3
tap 'Choose|Scegli|Files'; sleep 6; shot 12_file; tap 'turno1'; sleep 4; shot 13_file_scelto
adb shell dumpsys activity activities | grep -m1 -i resumed | grep -qi documentsui && { tap 'turno1'; sleep 4; shot 13b_secondo_tocco; adb shell input keyevent 4; sleep 2; }
at ritorno; sleep 5; shot 14_ritorno
at assente; sleep 8; shot 15_assente
adb logcat -d | grep -E " flutter |AndroidRuntime|OnBackInvoked" | tail -120 > prova/registro.txt
