import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'native.dart';

enum SyncMode {
  last('Solo l’ultimo turno'),
  fresh('Tutti i turni nuovi'),
  ask('Scelgo ogni volta');

  const SyncMode(this.label);
  final String label;
}

const appVersion = '1.3.0';

/// Fasi dello scarico, nell'ordine in cui avvengono.
enum JobPhase { connect, choose, download, upload, analyze }

late AppState app;

/// Stato dell'app: impostazioni, kart, coda degli invii e operazione in corso.
class AppState extends ChangeNotifier {
  AppState(this.native, {this.base = 'https://www.sim2track.racing'}) {
    native.onProgress = _onProgress;
  }
  final Native native;
  final String base;

  bool loaded = false;
  String dir = '', code = '', kind = '', ownerName = '';
  List<Pilot> pilots = [];
  List<Kart> karts = [];
  List<FleetKart> fleet = [];
  List<QueueItem> queue = [];
  final Set<String> sent = {};
  SyncMode mode = SyncMode.last;
  bool sendSetup = true;
  int uploads = 0; // cresce a ogni turno arrivato: l'elenco dei turni si aggiorna

  // operazione in corso
  bool busy = false;
  String busyKart = '', message = '';
  JobPhase phase = JobPhase.connect;
  int done = 0, total = 0; // byte della fase in corso
  String newVersion = '', newUrl = ''; // versione più recente pubblicata sul portale
  bool _cancel = false;

  // schermata aperta
  static const portalTab = 3, portalHome = '/hub/dashboard.php';
  int tab = 0;
  String? portalPath; // pagina del portale da aprire

  void showTab(int i) {
    if (tab == portalTab && i != tab && signedIn) unawaited(refreshFleet()); // sul portale il kart in uso può essere cambiato
    tab = i;
    notifyListeners();
  }

  Future<void> refreshFleet() async {
    try {
      final j = await api('a=me');
      if (j['name'] == ownerName) { _readFleet(j); await save(); }
    } on AppError { /* resta l'elenco che c'è */ }
  }

  void showPortal(String path) { portalPath = path; showTab(portalTab); }

  /// Chiede quali turni scaricare. La imposta la schermata Box.
  Future<List<AimSession>?> Function(Kart, List<AimSession>)? chooser;

  bool get signedIn => code.isNotEmpty && kind.isNotEmpty;
  bool get isTeam => kind == 'team';

  // ---------------------------------------------------------------- memoria del telefono

  Future<void> load() async {
    try {
      dir = await native.init();
      final f = File('$dir/stato.json');
      if (f.existsSync()) _read(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Stato non letto: $e'); // file rovinato: si riparte dalla configurazione
    }
    queue.removeWhere((q) => !File(q.path).existsSync());
    loaded = true;
    notifyListeners();
    if (!signedIn) return;
    if (queue.any((q) => !q.blocked)) unawaited(flushQueue());
    try {
      final j = await api('a=me');
      _checkVersion(j['app']);
      if (j['name'] == ownerName) { _readFleet(j); await save(); }
      notifyListeners();
    } on AppError { /* senza rete si controlla la prossima volta */ }
  }

  // ---------------------------------------------------------------- mezzi della flotta

  void _readFleet(Map<String, dynamic> j) {
    pilots = _list(j['pilots'], Pilot.fromJson);
    fleet = _list(j['fleet'], FleetKart.fromJson);
  }

  Pilot? _pilot(int id) { for (final p in pilots) { if (p.id == id) return p; } return null; }
  List<FleetKart> fleetFor(int pilotId) { final ids = _pilot(pilotId)?.karts ?? const <int>[]; return [for (final f in fleet) if (ids.contains(f.id)) f]; }
  FleetKart? fleetKart(int id) { for (final f in fleet) { if (f.id == id) return f; } return null; }

  /// Mezzo a cui andranno i turni: la scelta fatta qui, altrimenti quello in uso del pilota.
  /// null = da scegliere, 0 = nessuno per scelta.
  int? assetFor(Kart k) {
    final own = fleetFor(k.pilotId);
    if (own.isEmpty) return null;
    if (k.assetId == 0 || own.any((f) => f.id == k.assetId)) return k.assetId;
    final d = _pilot(k.pilotId)?.kart ?? 0;
    return own.any((f) => f.id == d) ? d : null;
  }
  bool needsAsset(Kart k) => fleetFor(k.pilotId).isNotEmpty && assetFor(k) == null;

  /// Sceglie il mezzo e lo tiene come predefinito del pilota anche sul portale.
  Future<void> pickAsset(Kart k, int id) async {
    k.assetId = id;
    final n = fleetKart(id)?.number ?? 0;
    if (n > 0) k.number = n;
    await save();
    if (id <= 0) return;
    try {
      await api('a=kart', post: {'driver': k.pilotId, 'asset': id});
    } on AppError { /* senza rete vale comunque su questo telefono */ }
  }

  Future<void> moveSession(int session, int asset) async {
    await api('a=kart', post: {'session': session, 'asset': asset});
    uploads++; // l'elenco dei turni si aggiorna
    notifyListeners();
  }

  void _checkVersion(Object? a) {
    if (a is! Map) return;
    final v = a['version'], u = a['url'];
    if (v is String && u is String && newer(v, appVersion)) { newVersion = v; newUrl = u; }
  }

  static bool newer(String a, String b) {
    List<int> n(String s) => [for (final x in s.split('.')) int.tryParse(x) ?? 0];
    final x = n(a), y = n(b);
    for (var i = 0; i < 3; i++) {
      final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
      if (p != q) return p > q;
    }
    return false;
  }

  List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) f) => v is List ? [for (final e in v) f(Map<String, dynamic>.from(e as Map))] : [];

  void _read(Map<String, dynamic> j) {
    code = j['code'] as String? ?? ''; kind = j['kind'] as String? ?? ''; ownerName = j['owner'] as String? ?? '';
    pilots = _list(j['pilots'], Pilot.fromJson); karts = _list(j['karts'], Kart.fromJson); fleet = _list(j['fleet'], FleetKart.fromJson); queue = _list(j['queue'], QueueItem.fromJson);
    sent.addAll([for (final s in j['sent'] as List? ?? const []) s as String]);
    mode = SyncMode.values.firstWhere((m) => m.name == j['mode'], orElse: () => SyncMode.last);
    sendSetup = j['sendSetup'] != false;
  }

  Future<void> _writing = Future.value();
  Future<void> save() {
    notifyListeners();
    if (dir.isEmpty) return Future.value();
    final keep = sent.length > 3000 ? sent.skip(sent.length - 3000) : sent;
    final text = jsonEncode({
      'code': code, 'kind': kind, 'owner': ownerName, 'mode': mode.name, 'sendSetup': sendSetup, 'sent': keep.toList(),
      'pilots': [for (final p in pilots) p.toJson()], 'karts': [for (final k in karts) k.toJson()], 'fleet': [for (final f in fleet) f.toJson()], 'queue': [for (final q in queue) q.toJson()],
    });
    return _writing = _writing.then((_) async {
      try {
        final t = File('$dir/stato.json.tmp');
        await t.writeAsString(text, flush: true);
        await t.rename('$dir/stato.json');
      } catch (e) {
        debugPrint('Stato non salvato: $e');
      }
    });
  }

  // ---------------------------------------------------------------- portale

  Future<Map<String, dynamic>> api(String query, {Object? post, String? withCode}) async {
    final r = await native.http(post == null ? 'GET' : 'POST', '$base/api/app.php?$query', {
      'X-API-KEY': withCode ?? code, 'Accept': 'application/json', if (post != null) 'Content-Type': 'application/json; charset=utf-8',
    }, body: post == null ? null : jsonEncode(post));
    final j = _json(r.body);
    if (r.code == 200 && j['status'] == 'ok') return j;
    throw AppError(_why(r.code, j), code: r.code);
  }

  static Map<String, dynamic> _json(String s) {
    try {
      final j = jsonDecode(s);
      if (j is Map<String, dynamic>) return j;
    } on FormatException { /* pagina di errore dell'hosting */ }
    return {};
  }

  static String _why(int code, Map<String, dynamic> j) {
    final m = j['message'];
    if (m is String && m.isNotEmpty) return m;
    if (code == 404) return 'Il portale non ha ancora la parte per l’app: va aggiornato.';
    return 'Il portale ha risposto con un errore ($code). Riprova tra poco.';
  }

  Future<void> signIn(String newCode) async {
    final j = await api('a=me', withCode: newCode.trim());
    final other = ownerName.isNotEmpty && (j['name'] != ownerName || j['kind'] != kind);
    code = newCode.trim(); kind = j['kind'] as String; ownerName = j['name'] as String;
    _readFleet(j);
    if (other) karts.removeWhere((k) => !pilots.any((p) => p.id == k.pilotId));
    if (karts.isEmpty) karts = [for (final (i, p) in pilots.indexed) Kart(id: 'k${p.id}', number: i + 1, pilotId: p.id, pilotName: p.name)];
    for (final q in queue) { q.blocked = false; }
    _checkVersion(j['app']);
    await save();
  }

  Future<void> refreshPilots() => signIn(code);

  Future<void> signOut() async {
    code = ''; kind = ''; tab = 0; portalPath = null;
    try { await native.portalForget(); } on AppError { /* accesso già assente */ }
    await save();
  }

  void addKart() {
    final n = karts.fold(0, (m, k) => k.number > m ? k.number : m) + 1;
    final p = pilots.isEmpty ? null : pilots.first;
    karts.add(Kart(id: 'k${DateTime.now().millisecondsSinceEpoch}', number: n, pilotId: p?.id ?? 0, pilotName: p?.name ?? ''));
    save();
  }

  // ---------------------------------------------------------------- scarico e invio

  void _onProgress(String kind, int done, int total) {
    this.done = done; this.total = total;
    // finito l'invio il portale legge il file e calcola curve e tempi: può durare diversi secondi
    if (kind == 'up' && total > 0 && done >= total) { phase = JobPhase.analyze; message = message.replaceFirst('invio al portale', 'il portale analizza il turno'); }
    notifyListeners();
  }

  void _enter(JobPhase p) { phase = p; done = total = 0; }

  void _say(String m) { message = m; notifyListeners(); }

  void _note(Kart k, String m, {bool ok = true}) { k.result = m; k.resultOk = ok; _say('Kart ${k.number}: $m'); }

  Future<void> cancel() async {
    _cancel = true;
    _say('Interrompo...');
    try { await native.cancel(); } on AppError { /* già fermo */ }
  }

  Future<void> _job(Future<void> Function() body) async {
    if (busy) return;
    busy = true; _cancel = false; _enter(JobPhase.connect);
    notifyListeners();
    try {
      await native.keepScreen(true);
      await body();
    } on AppError catch (e) {
      _say(e.message);
    } catch (e) {
      _say('Operazione non riuscita: $e');
    } finally {
      busy = false; busyKart = '';
      try { await native.keepScreen(false); } on AppError { /* solo lo schermo acceso */ }
      await save();
    }
  }

  /// Scarica dai kart indicati e invia. Con [current] usa il Wi-Fi già scelto nel telefono.
  Future<void> sync(List<Kart> list, {bool current = false}) => _job(() async {
        var got = 0, problems = 0;
        for (final k in list) {
          if (_cancel) break;
          busyKart = k.id; _enter(JobPhase.connect);
          try {
            final n = await _fetch(k, current);
            got += n;
            if (n > 0) await _send();
          } on AppError catch (e) {
            problems++;
            _note(k, e.message, ok: false);
          }
        }
        if (_cancel) return _say('Interrotto. I turni già scaricati restano sul telefono.');
        if (got == 0 && queue.any((q) => !q.blocked)) await _send(); // turni rimasti da prima
        if (list.length > 1) _say(problems > 0 ? '$got turni scaricati, $problems kart da ricontrollare' : '$got turni scaricati');
      });

  Future<int> _fetch(Kart k, bool current) async {
    _say(current ? 'Kart ${k.number}: leggo il MyChron collegato' : 'Kart ${k.number}: cerco ${k.ssid}. Se Android lo chiede, conferma la rete.');
    try {
      final all = await native.connect(k.ssid, k.bssid, current: current);
      if (all.isEmpty) throw const AppError('Nessun turno sul MyChron');
      final fresh = [for (final s in all) if (!sent.contains(s.key(k.ssid))) s];
      List<AimSession> pick;
      switch (mode) {
        case SyncMode.last: pick = [all.first];
        case SyncMode.fresh: pick = fresh;
        case SyncMode.ask:
          _enter(JobPhase.choose);
          _say('Kart ${k.number}: scegli i turni');
          pick = await chooser?.call(k, all) ?? const [];
          if (pick.isEmpty) { _note(k, 'Nessun turno scelto'); return 0; }
      }
      if (pick.isEmpty) { _note(k, 'Tutti i turni sono già sul portale'); return 0; }
      var n = 0;
      for (final s in pick) {
        if (_cancel) break;
        final path = '$dir/turni/${k.id}/${s.recorded.replaceAll(RegExp('[^0-9]'), '')}_${s.name}';
        if (queue.any((q) => q.path == path)) { n++; continue; }
        _enter(JobPhase.download);
        _say('Kart ${k.number}: scarico il turno ${s.recorded.isEmpty ? '' : 'delle ${s.recorded.substring(11, 16)} '}(${n + 1} di ${pick.length})');
        await native.download(s, path);
        // la scheda descrive il kart com'è adesso: vale per l'ultimo turno, non per quelli vecchi
        final setup = sendSetup && k.setup.confirmed && s.name == all.first.name ? k.setup.copy() : null;
        queue.add(QueueItem(path: path, name: s.name, recorded: s.recorded, kartId: k.id, kartNumber: k.number, pilotId: k.pilotId, pilotName: k.pilotName, ssid: k.ssid, sentKey: s.key(k.ssid), assetId: assetFor(k), setup: setup));
        n++;
        await save();
      }
      return n;
    } finally {
      try { await native.disconnect(); } on AppError { /* già scollegato */ }
    }
  }

  Future<void> flushQueue({bool retryBlocked = false}) => _job(() async {
        if (retryBlocked) { for (final q in queue) { q.blocked = false; } }
        await _send();
      });

  /// Invia la coda. Un turno resta sul telefono finché il portale non conferma di averlo.
  Future<void> _send() async {
    for (final q in [...queue]) {
      if (_cancel) return;
      if (q.blocked) continue;
      if (!pilots.any((p) => p.id == q.pilotId)) { // scaricato con un altro codice: non deve finire al pilota sbagliato
        q.blocked = true; q.error = '${q.pilotName} non è tra i piloti di questo codice';
        continue;
      }
      Kart? k;
      for (final x in karts) { if (x.id == q.kartId) k = x; }
      _enter(JobPhase.upload);
      _say('Kart ${q.kartNumber}: invio al portale');
      ({int code, String body}) r;
      try {
        r = await _uploadWithRetry(q);
      } on AppError {
        q.error = 'In attesa di internet';
        const m = 'Internet assente: il turno è al sicuro sul telefono e parte appena torna la rete';
        if (k != null) { _note(k, m, ok: false); } else { _say(m); }
        return save();
      }
      final j = _json(r.body);
      if ((r.code == 200 || r.code == 201) && j['status'] == 'success') {
        sent.add(q.sentKey);
        queue.remove(q); uploads++;
        try { await File(q.path).delete(); } on FileSystemException { /* si libera al prossimo giro */ }
        final best = (j['best_lap_ms'] as num?)?.toInt() ?? 0;
        final track = j['track'] as String? ?? 'Inviato';
        final m = j['duplicate'] == true ? 'Turno già presente sul portale' : best > 0 ? '$track, ${_lap(best)}' : '$track, nessun giro completo';
        if (k != null) { _note(k, m); } else { _say(m); }
      } else {
        q.error = _why(r.code, j);
        // 4xx: riprovare da soli non serve, decide la persona. Gli altri errori sono temporanei.
        q.blocked = r.code >= 400 && r.code < 500 && r.code != 408 && r.code != 429;
        if (k != null) { _note(k, q.error, ok: false); } else { _say(q.error); }
        if (r.code == 401) return save();
      }
      await save();
    }
  }

  static String _lap(int ms) => ms >= 60000 ? '${ms ~/ 60000}:${((ms % 60000) / 1000).toStringAsFixed(3).padLeft(6, '0')}' : (ms / 1000).toStringAsFixed(3);

  /// Appena lasciato il Wi-Fi del MyChron il telefono può metterci qualche secondo a tornare online.
  Future<({int code, String body})> _uploadWithRetry(QueueItem q) async {
    for (var i = 0; ; i++) {
      try {
        return await native.http('POST', '$base/api/telemetry_upload_batch.php', {
          'Content-Type': 'application/octet-stream', 'X-API-KEY': code, 'X-DRIVER-ID': '${q.pilotId}', 'X-KART-ID': '${q.kartNumber}',
          'X-AIM-SERIAL': q.ssid, 'X-ORIGINAL-NAME': q.name, 'X-RECORDED-AT': q.recorded, 'X-UPLOAD-SETUP': q.setup == null ? '0' : '1', if (q.assetId != null) 'X-FLEET-ASSET': '${q.assetId}', ...?q.setup?.headers(),
        }, file: q.path);
      } on AppError {
        if (i >= 2 || _cancel) rethrow;
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    }
  }

  Future<void> removeQueued(QueueItem q) async {
    queue.remove(q);
    try { await File(q.path).delete(); } on FileSystemException { /* già assente */ }
    await save();
  }

  /// File scelto dal telefono: .xrz, .hrz, .xrk oppure CSV di RaceStudio.
  Future<bool> importFile(Pilot p, {int? assetId}) async {
    final f = await native.pickFile();
    if (f == null) return false;
    if (!RegExp(r'\.(xrz|hrz|xrk|csv)$', caseSensitive: false).hasMatch(f.name)) {
      try { await File(f.path).delete(); } on FileSystemException { /* copia temporanea */ }
      throw const AppError('Formato non supportato. Servono file .xrz, .hrz, .xrk oppure CSV di RaceStudio.');
    }
    queue.add(QueueItem(path: f.path, name: f.name, recorded: '', kartId: '', kartNumber: 1, pilotId: p.id, pilotName: p.name, ssid: '', sentKey: 'file|${f.name}|${f.size}', assetId: assetId));
    await save();
    final before = uploads;
    await flushQueue();
    if (uploads == before) throw AppError(message);
    return true;
  }
}
