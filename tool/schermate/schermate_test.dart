import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim2track_app/app_state.dart';
import 'package:sim2track_app/main.dart';
import 'package:sim2track_app/native.dart';
import 'package:sim2track_app/pages/session_page.dart';
import 'package:sim2track_app/theme.dart';

/// Finto telefono: MyChron con due turni e portale che risponde.
class FakePhone {
  FakePhone(this.dir);
  final String dir;
  bool online = true;
  int uploadCode = 201;
  int active = 3; // kart in uso di Anna
  final moves = <String>[];
  final uploads = <Map<Object?, Object?>>[];
  final detail = File('test/turno.json').readAsStringSync();

  Future<Object?> call(MethodCall c) async {
    switch (c.method) {
      case 'init': return dir;
      case 'connect': return [
          {'name': 'a_9.xrz', 'size': 10, 'recorded': '2026-11-07 16:13:56', 'laps': 8, 'track': 'F.Corta'},
          {'name': 'a_2.xrz', 'size': 10, 'recorded': '2026-11-07 14:37:11', 'laps': 7, 'track': 'F.Corta'},
        ];
      case 'download':
        final a = c.arguments as Map;
        File(a['path'] as String)..createSync(recursive: true)..writeAsStringSync('0123456789');
        return true;
      case 'http':
        if (!online) throw PlatformException(code: 'io', message: 'assente');
        final a = c.arguments as Map, u = a['url'] as String;
        if (u.contains('a=me')) return {'code': 200, 'body': jsonEncode({'status': 'ok', 'kind': 'team', 'name': 'Scuderia Prova', 'fleet': [{'id': 3, 'name': 'Telaio 1 OK-N', 'number': 11}, {'id': 4, 'name': 'Telaio 2 OK-N', 'number': 22}],
          'pilots': [{'id': 7, 'name': 'Anna', 'email': 'a@x.it', 'karts': [3, 4], 'kart': active}, {'id': 6, 'name': 'Bruno', 'email': 'b@x.it'}]})};
        if (u.contains('a=sessions')) return {'code': 200, 'body': jsonEncode({'status': 'ok', 'more': false, 'sessions': [{'id': 98, 'track': 'Franciacorta Karting Track', 'best': 48725, 'at': '2026-11-07 15:13:56', 'driver_id': 7, 'driver': 'Anna', 'condition': 'Asciutto', 'setup': true}]})};
        if (u.contains('a=session')) return {'code': 200, 'body': detail};
        if (u.contains('upload_batch')) {
          uploads.add(a['headers'] as Map);
          return {'code': uploadCode, 'body': jsonEncode(uploadCode == 201 ? {'status': 'success', 'best_lap_ms': 48725, 'track': 'Franciacorta'} : {'status': 'error', 'message': 'Rifiutato'})};
        }
        return {'code': 404, 'body': ''};
      default: return true;
    }
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late FakePhone phone;

  setUpAll(() async {
    for (final e in {'Barlow': ['Barlow-Regular', 'Barlow-Medium', 'Barlow-SemiBold'], 'BarlowCondensed': ['BarlowCondensed-Medium', 'BarlowCondensed-SemiBold']}.entries) {
      final l = FontLoader(e.key);
      for (final f in e.value) { l.addFont(rootBundle.load('assets/fonts/$f.ttf')); }
      await l.load();
    }
  });
  setUpAll(() async {
    final l = FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await l.load();
  });
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('s2t_test');
    phone = FakePhone(tmp.path);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sim2track/native'), phone.call);
    // La pagina integrata vive solo su un telefono vero: qui basta che la scheda si apra
    binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => switch (c.method) { 'create' => 1, 'resize' => {'width': 360.0, 'height': 640.0}, _ => null });
    app = AppState(Native());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> ready() async {
    await app.load();
    await app.signIn('S2T-AAAA-BBBB-CCCC-DDDD');
    app.karts.first.ssid = 'AiM-MYC5-1';
  }

  testWidgets('immagini delle schermate', (t) async {
    t.view.physicalSize = const Size(400 * 2, 860 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    var n = 0;
    Future<void> shot(String name) async {
      await t.pump(const Duration(milliseconds: 600));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('immagini/${n++}_$name.png'));
    }
    await t.runAsync(app.load);
    await t.pumpWidget(const Sim2TrackApp());
    await shot('codice');
    await t.runAsync(ready);
    app.dir = '';
    app.karts.first..number = 65..result = 'Franciacorta Karting Track, 48.725';
    await t.pump();
    await shot('box');
    app.busy = true; app.phase = JobPhase.download; app.busyKart = app.karts.first.id; app.message = 'Kart 65: scarico il turno delle 16:13 (1 di 1)';
    app.native.onProgress!('down', 780 * 1024, 1229 * 1024);
    await shot('scarico');
    app.phase = JobPhase.upload; app.message = 'Kart 65: invio al portale';
    app.native.onProgress!('up', 1229 * 1024, 1229 * 1024);
    await shot('analisi');
    app.busy = false; app.busyKart = ''; app.message = '';
    app.native.onProgress!('down', 0, 1);
    await t.tap(find.text('Cambia').first);
    await t.pump();
    await shot('scelta_kart');
    await t.tapAt(const Offset(200, 40));
    await t.pump(); await t.pump(const Duration(milliseconds: 500));
    for (final tab in ['Assetto', 'Turni', 'Portale']) {
      await t.tap(find.text(tab).last);
      await shot(tab.toLowerCase());
    }
    await t.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: const SessionPage(id: 98, title: 'Circuito di prova')));
    await t.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 7; i++) {
      await shot('turno');
      await t.drag(find.byType(ListView).first, const Offset(0, -700));
    }
  });
}
