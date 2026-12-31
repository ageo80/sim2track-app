# Sim2Track per Android

Versione 1.3.0. Per pubblicarne una nuova cambia il numero in `pubspec.yaml`, in `lib/app_state.dart` e, sul portale, in `includes/app_release.php`.

App Flutter che sostituisce il Pit-Pad: si collega al Wi-Fi del MyChron, scarica i turni, li invia al portale con la scheda assetto e mostra l'analisi.

## Prima di tutto
1. Aggiorna il portale con `sim2track-3.zip`: l'app usa il file nuovo `api/app.php`.
2. Sul portale, menu Dispositivi, crea un codice pilota oppure un codice team.

## Ottenere l'APK

### Con GitHub, senza installare niente
1. Crea un repository **privato** e vuoto, per esempio `sim2track-app`.
2. Carica tutto il contenuto di questa cartella, compresa la cartella nascosta `.github`.
3. Apri la scheda Actions: dopo circa 10 minuti trovi `Sim2Track-apk` da scaricare.
4. Copia l'APK sul telefono e aprilo. Android chiede di consentire le app da questa fonte.

### Sul tuo computer
Servono Flutter stabile e Android Studio.
```
flutter pub get
dart run tool/prepara.dart
flutter test
flutter build apk --release
```
L'APK è in `build/app/outputs/flutter-apk/app-release.apk`. `prepara.dart` crea la cartella `android/` con la tua versione di Flutter: rilancialo dopo ogni modifica in `android_files/`.

### Aggiornare senza disinstallare
Android accetta un aggiornamento solo se ha la stessa firma. Compilando sempre sullo stesso computer è automatico. Con GitHub crea una chiave una volta sola:
```
keytool -genkeypair -keystore firma.keystore -storepass android -keypass android -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Sim2Track"
base64 -w0 firma.keystore
```
Incolla il risultato nel repository, Settings, Secrets and variables, Actions, con nome `FIRMA_B64`. Conserva `firma.keystore` e non caricarlo nel repository. Per il Play Store servirà una firma diversa.

## Primo uso
1. Inserisci il codice: i piloti compaiono da soli.
2. Apri un kart e tocca "Cerca il MyChron". Android chiede il permesso Posizione perché è il modo in cui mostra le reti Wi-Fi vicine; l'app non legge la posizione.
3. In Assetto controlla i valori e conferma.
4. Al box tocca "Scarica e invia". Android può chiedere di confermare la rete del MyChron.

Se il telefono non trova il MyChron, collegalo a mano dalle impostazioni Wi-Fi e usa "Usa il Wi-Fi già collegato" nel menu del kart.

## Da sapere
- Serve Android 10 o successivo.
- Il telefono usa il Wi-Fi per il MyChron e la rete dati per il portale. Senza campo i turni restano salvati e partono alla riapertura o con "Invia adesso".
- La scheda assetto accompagna solo l'ultimo turno: quelli vecchi potrebbero aver avuto un altro assetto.
- Solo MyChron via Wi-Fi. Per Alfano non c'è un collegamento diretto: si può caricare solo un file .xrz, .hrz, .xrk o un CSV di RaceStudio.

## Dentro il progetto
- `lib/`: schermate e logica in Dart, senza pacchetti esterni.
- `android_files/java/.../AimClient.java`: protocollo del MyChron, lo stesso di `aim_protocol.h`.
- `android_files/java/.../MainActivity.java`: Wi-Fi, permessi, file.
- `test/`: prove con un telefono finto e un turno inventato.

## Portale dentro l'app
La scheda Portale è una pagina integrata (`PortalView.java`). L'accesso si fa una volta con email e password del portale e, con "Resta collegato", vale 60 giorni dall'ultimo uso. "Cambia codice" nell'app cancella anche questo accesso. Restano nell'app il portale e l'accesso con Steam; gli altri siti si aprono nel browser.

Il flusso "Prova su emulatore" apre la pagina su un telefono Android simulato e salva le immagini nel ramo `prova-immagini`: parte inviando il ramo `prova`.
