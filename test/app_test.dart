import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim2track_app/app_state.dart';
import 'package:sim2track_app/main.dart';
import 'package:sim2track_app/models.dart';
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
        if (u.contains('a=kart')) { moves.add(a['body'] as String); return {'code': 200, 'body': '{"status":"ok"}'}; }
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

  test('scarica, invia e ricorda il turno', () async {
    await ready();
    app.karts.first.setup.confirmed = true;
    await app.sync([app.karts.first]);
    expect(phone.uploads, hasLength(1));
    expect(phone.uploads.first['X-DRIVER-ID'], '7');
    expect(phone.uploads.first['X-GEAR-RATIO'], '11/82');
    expect(phone.uploads.first['X-FLEET-ASSET'], '3'); // il kart in uso del pilota
    expect(app.queue, isEmpty);
    expect(app.karts.first.result, 'Franciacorta, 48.725');
    app.mode = SyncMode.fresh; // resta solo il turno più vecchio, senza la scheda di oggi
    await app.sync([app.karts.first]);
    expect(phone.uploads, hasLength(2));
    expect(phone.uploads.last['X-UPLOAD-SETUP'], '0');
  });

  test('senza internet il turno resta sul telefono e riparte', () async {
    await ready();
    phone.online = false;
    await app.sync([app.karts.first]);
    expect(app.queue, hasLength(1));
    expect(File(app.queue.first.path).existsSync(), isTrue);
    final again = AppState(Native()); // come alla riapertura dell'app
    phone.online = true;
    await again.load();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(again.queue, isEmpty);
    expect(phone.uploads, hasLength(1));
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('un turno rifiutato non si perde e non si ripete da solo', () async {
    await ready();
    phone.uploadCode = 422;
    await app.sync([app.karts.first]);
    expect(app.queue.single.blocked, isTrue);
    await app.flushQueue();
    expect(phone.uploads, hasLength(1));
  });

  test('tempi e numeri', () {
    expect(lapTime(48725), '48.725');
    expect(lapTime(62314), '1:02.314');
    expect(lapTime(0), '--.---');
    expect(dateTimeIt('2026-11-07 15:13:56'), '07/11/2026, 15:13');
    expect(signed(-0.533), '−0,533');
  });

  test('analisi letta per intero', () {
    final d = SessionDetail(jsonDecode(phone.detail) as Map<String, dynamic>);
    expect(d.corners, hasLength(6));
    expect(d.priorities, isNotEmpty);
    expect(d.trace!.length, 300);
    expect(d.bestLine!.v, hasLength(300));
    expect(d.mods.first.to, '1400 mm');
  });

  testWidgets('le barre seguono lo scarico e l’invio', (t) async {
    await t.runAsync(ready);
    await t.pumpWidget(const Sim2TrackApp());
    app.busy = true; app.phase = JobPhase.download; app.message = 'Kart 1: scarico';
    app.native.onProgress!('down', 300 * 1024, 1200 * 1024);
    await t.pump();
    expect(find.textContaining('25%'), findsOneWidget);
    app.native.onProgress!('down', 900 * 1024, 1200 * 1024);
    await t.pump();
    expect(find.textContaining('75%'), findsOneWidget);
    app.phase = JobPhase.upload; app.message = 'Kart 1: invio al portale';
    app.native.onProgress!('up', 600 * 1024, 1200 * 1024);
    await t.pump();
    expect(find.textContaining('50%'), findsOneWidget);
    app.native.onProgress!('up', 1200 * 1024, 1200 * 1024);
    await t.pump();
    expect(find.text('Kart 1: il portale analizza il turno'), findsOneWidget);
    expect(find.text('analisi in corso'), findsOneWidget);
    app.busy = false;
  });

  testWidgets('il portale resta nell’app e il tasto indietro segue le pagine', (t) async {
    await t.runAsync(ready);
    final calls = <String>[];
    var pages = 1;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sim2track/native'), (c) async {
      if (c.method.startsWith('portal')) calls.add('${c.method} ${c.arguments ?? ''}'.trim());
      if (c.method == 'portalBack') return pages-- > 0;
      return phone.call(c);
    });
    await t.pumpWidget(const Sim2TrackApp());
    expect(find.byType(AndroidView), findsNothing); // non si carica finché non serve
    app.showPortal('/hub/academy_giro.php?id=98');
    await t.pump(); await t.pump();
    final v = t.widget<AndroidView>(find.byType(AndroidView));
    expect((v.creationParams as Map)['url'], 'https://www.sim2track.racing/hub/academy_giro.php?id=98');
    app.showPortal('/hub/live.php');
    await t.pump();
    expect(calls, contains('portalOpen https://www.sim2track.racing/hub/live.php'));
    app.native.onPortal!('error', 'Il portale non si apre');
    await t.pump();
    await t.tap(find.text('Riprova'));
    await t.pump();
    expect(calls, contains('portalReload'));
    expect(find.text('Riprova'), findsNothing);
    await t.binding.handlePopRoute(); await t.pump();
    expect(app.tab, AppState.portalTab); // c'era una pagina precedente
    await t.binding.handlePopRoute(); await t.pump();
    expect(app.tab, 0);
    expect(calls, contains('portalVisible false'));
    await t.runAsync(app.signOut);
    await t.pump();
    expect(calls, contains('portalForget'));
  });

  test('ogni turno va al kart scelto e i turni in attesa non si spostano', () async {
    await ready();
    final k = app.karts.first;
    expect(app.assetFor(k), 3);
    phone.online = false;
    await app.sync([k]);
    expect(app.queue.single.assetId, 3);
    phone.online = true;
    await app.pickAsset(k, 4);
    expect(k.number, 22);
    expect(phone.moves.single, contains('"asset":4'));
    await app.flushQueue();
    expect(phone.uploads.last['X-FLEET-ASSET'], '3');
    k.assetId = 0;
    expect(app.assetFor(k), 0);
    final other = Kart(id: 'x', pilotId: 6);
    expect(app.needsAsset(other), isFalse); // senza flotta non si chiede nulla
    expect(app.assetFor(other), isNull);
  }, timeout: const Timeout(Duration(minutes: 1)));

  testWidgets('senza un kart in uso l’app lo chiede prima di scaricare', (t) async {
    phone.active = 0;
    await t.runAsync(ready);
    await t.pumpWidget(const Sim2TrackApp());
    expect(find.text('Scegli il kart della flotta'), findsOneWidget);
    await t.tap(find.text('Scarica e invia'));
    await t.pump(); await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Quale kart usa Anna?'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.text('Telaio 2 OK-N'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump(); await t.pump(const Duration(milliseconds: 500));
    for (var i = 0; i < 20 && phone.uploads.isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(phone.uploads.first['X-FLEET-ASSET'], '4');
  });

  test('confronto delle versioni', () {
    expect(AppState.newer('1.2.0', '1.1.0'), isTrue);
    expect(AppState.newer('1.10.0', '1.9.3'), isTrue);
    expect(AppState.newer('1.1.0', '1.1.0'), isFalse);
    expect(AppState.newer('1.0.9', '1.1.0'), isFalse);
  });

  // Schermate su un telefono piccolo e con testo ingrandito: un contenuto che esce dai bordi fa fallire la prova.
  for (final scale in [1.0, 1.3]) {
    testWidgets('schermate, testo x$scale', (t) async {
      t.view.physicalSize = const Size(360 * 3, 740 * 3);
      t.view.devicePixelRatio = 3;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(() { t.view.reset(); t.platformDispatcher.clearAllTestValues(); });
      await t.runAsync(ready);
      await t.pumpWidget(const Sim2TrackApp());
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Scuderia Prova'), findsOneWidget);
      for (final tab in ['Assetto', 'Turni', 'Portale', 'Box']) {
        await t.tap(find.text(tab).last);
        await t.pump(const Duration(milliseconds: 500));
      }
      await t.tap(find.byTooltip('Impostazioni'));
      await t.pump(); await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Cambia codice'), findsOneWidget);
      await t.pumpWidget(MaterialApp(theme: buildTheme(), home: const SessionPage(id: 98, title: 'Franciacorta')));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Hai già nelle mani'), findsOneWidget);
      for (var i = 0; i < 22; i++) {
        await t.drag(find.byType(ListView).first, const Offset(0, -450));
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Giro 10'), findsOneWidget);
    });
  }
}
