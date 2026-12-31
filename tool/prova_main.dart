// Solo per la prova su emulatore: apre il portale senza un codice vero e percorre i casi principali.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sim2track_app/app_state.dart';
import 'package:sim2track_app/main.dart';
import 'package:sim2track_app/native.dart';

const _page = 'data:text/html,<meta name=viewport content="width=device-width"><body style="background:%23243443;color:white;font-size:20px;padding:20px">'
    '<input type=file multiple onchange="document.getElementById(\'r\').textContent=\'SCELTI \'+this.files.length"><p id=r>nessun file</p>'
    '<p><select style="font-size:20px"><option>Asciutto<option>Bagnato</select></p>'
    '<p><button style="font-size:24px" onclick="document.getElementById(\'c\').textContent=confirm(\'Confermi?\')?\'CONFERMATO\':\'NO\'">Conferma</button> <span id=c></span></p>'
    '<p><a style="color:cyan;font-size:24px" href="https://example.com/">Esterno</a></p>';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  app = AppState(Native())..loaded = true..code = 'prova'..kind = 'pilota'..ownerName = 'Prova';
  runApp(const Sim2TrackApp());
  Future<void> step(String name, int seconds, void Function() f) async {
    f();
    debugPrint('PROVA $name');
    await Future<void>.delayed(Duration(seconds: seconds));
  }
  await step('avvio', 8, () {});
  await step('accesso', 75, () => app.showPortal('/hub/dashboard.php'));
  await step('gare', 20, () => app.showPortal('/events.php'));
  await step('indietro', 15, () => unawaited(app.native.portalBack()));
  await step('comandi', 110, () => unawaited(app.native.portalOpen(_page)));
  await step('box', 8, () => app.showTab(0));
  await step('ritorno', 10, () => app.showTab(3));
  await step('assente', 15, () => unawaited(app.native.portalOpen('https://non-esiste.sim2track.racing/')));
  await step('fine', 1, () {});
}
