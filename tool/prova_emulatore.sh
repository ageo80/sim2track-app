#!/bin/bash
# Usato dal flusso "Prova su emulatore"
set -u
mkdir -p prova; adb install -r build/app/outputs/flutter-apk/app-debug.apk
echo prova > /tmp/turno1.xrz; echo prova > /tmp/turno2.xrz; adb push /tmp/turno1.xrz /tmp/turno2.xrz /sdcard/Download/
adb logcat -c; adb shell am start -n racing.sim2track.app/.MainActivity
shot() { adb exec-out screencap -p > "prova/$1.png"; }
at() { for i in $(seq 1 150); do adb logcat -d | grep -q "PROVA $1" && return; sleep 1; done; echo "manca $1"; }
# tocca l'elemento con quel testo
tap() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb pull /sdcard/u.xml "prova/u.xml" >/dev/null 2>&1
  python3 - "$1" <<'P' | while read -r x y; do adb shell input tap $x $y; done
import re,sys
s=open('prova/u.xml',encoding='utf8').read()
for n in re.findall(r'<node [^>]*>',s):
    if re.search(r'(text|content-desc|class|hint)="[^"]*'+sys.argv[1],n):
        a=list(map(int,re.findall(r'\d+',re.search(r'bounds="([^"]*)"',n)[1]))); print((a[0]+a[2])//2,(a[1]+a[3])//2); break
P
}
at accesso; sleep 22; shot 1_accesso; tap 'widget.EditText'; sleep 4; adb shell input text pilota@esempio.it; sleep 2; shot 2_tastiera; adb shell input keyevent 4
at gare; sleep 14; shot 3_gare
at indietro; sleep 9; shot 4_indietro
at comandi; sleep 5; shot 5_comandi
tap 'Choose|Scegli|Files'; sleep 9; shot 6_file; tap 'turno1'; sleep 6; shot 7_file_scelto
tap 'Conferma'; sleep 3; shot 8_conferma; tap '^OK$|"OK'; tap 'OK"'; sleep 2; shot 9_confermato
tap 'Asciutto'; sleep 3; shot 10_menu; adb shell input keyevent 4; sleep 2
tap 'Esterno'; sleep 9; shot 11_esterno; adb shell am start -n racing.sim2track.app/.MainActivity
at ritorno; sleep 5; shot 12_ritorno
at assente; sleep 8; shot 13_assente
adb logcat -d | grep -iE "flutter|AndroidRuntime|sim2track" | tail -150 > prova/registro.txt
