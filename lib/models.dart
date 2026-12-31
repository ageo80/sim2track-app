/// Dati salvati sul telefono e risposte del portale.
library;

double? _d(Object? v) => v is num ? v.toDouble() : null;
int _i(Object? v, [int or = 0]) => v is num ? v.toInt() : or;
String _s(Object? v) => v is String ? v : '';
List<Map<String, dynamic>> _maps(Object? v) => v is List ? [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)] : [];

class Pilot {
  const Pilot(this.id, this.name, this.email, {this.karts = const [], this.kart = 0});
  final int id;
  final String name, email;
  final List<int> karts; // mezzi della flotta che può usare
  final int kart; // quello in uso, 0 se da scegliere
  factory Pilot.fromJson(Map<String, dynamic> j) =>
      Pilot(_i(j['id']), _s(j['name']), _s(j['email']), karts: [for (final e in j['karts'] is List ? j['karts'] as List : const []) if (e is num) e.toInt()], kart: _i(j['kart']));
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email, 'karts': karts, 'kart': kart};
}

/// Un mezzo della flotta sul portale: lì si contano le ore motore.
class FleetKart {
  const FleetKart(this.id, this.name, this.number);
  final int id, number;
  final String name;
  String get label => number > 0 ? '#$number $name' : name;
  factory FleetKart.fromJson(Map<String, dynamic> j) => FleetKart(_i(j['id']), _s(j['name']), _i(j['number']));
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'number': number};
}

/// Scheda assetto. [confirmed] resta falso finché qualcuno non la controlla: prima di allora non viene inviata.
class KartSetup {
  KartSetup();
  bool confirmed = false;
  int pinion = 11, crown = 82, width = 1395;
  double fl = 0.60, fr = 0.60, rl = 0.60, rr = 0.60;
  String track = 'Asciutto', axle = 'Medio (M)', hubs = '', tires = '', torsion = '', notes = '';

  static const tracks = ['Asciutto', 'Umido', 'Bagnato'];
  static const axles = ['Morbido (S)', 'Medio (M)', 'Duro (H)', 'Extra-Duro (HH)'];

  factory KartSetup.fromJson(Map<String, dynamic> j) {
    final s = KartSetup();
    String text(String k, String or) => _s(j[k]).isEmpty ? or : _s(j[k]);
    s.confirmed = j['confirmed'] == true;
    s.pinion = _i(j['pinion'], s.pinion); s.crown = _i(j['crown'], s.crown); s.width = _i(j['width'], s.width);
    s.fl = _d(j['fl']) ?? s.fl; s.fr = _d(j['fr']) ?? s.fr; s.rl = _d(j['rl']) ?? s.rl; s.rr = _d(j['rr']) ?? s.rr;
    s.track = tracks.contains(j['track']) ? _s(j['track']) : s.track;
    s.axle = text('axle', s.axle);
    s.hubs = _s(j['hubs']); s.tires = _s(j['tires']); s.torsion = _s(j['torsion']); s.notes = _s(j['notes']);
    return s;
  }

  Map<String, dynamic> toJson() => {
        'confirmed': confirmed, 'pinion': pinion, 'crown': crown, 'width': width, 'fl': fl, 'fr': fr, 'rl': rl, 'rr': rr,
        'track': track, 'axle': axle, 'hubs': hubs, 'tires': tires, 'torsion': torsion, 'notes': notes,
      };

  KartSetup copy() => KartSetup.fromJson(toJson());

  Map<String, String> headers() => {
        'X-TRACK-CONDITION': track,
        'X-GEAR-RATIO': '$pinion/$crown',
        'X-TIRE-PRESSURES': [fl, fr, rl, rr].map((v) => v.toStringAsFixed(2)).join(','),
        'X-REAR-WIDTH': '$width',
        'X-AXLE-TYPE': axle, 'X-WHEEL-HUBS': hubs, 'X-TIRE-MODEL': tires, 'X-TORSION-BAR': torsion, 'X-SETUP-NOTES': notes,
      };
}

/// Un kart con il suo MyChron e il suo pilota.
class Kart {
  Kart({required this.id, this.number = 1, this.pilotId = 0, this.pilotName = '', this.ssid = '', this.bssid = '', this.assetId = -1, KartSetup? setup}) : setup = setup ?? KartSetup();
  final String id;
  int number, pilotId;
  int assetId; // mezzo della flotta: -1 quello in uso del pilota, 0 nessuno
  String pilotName, ssid, bssid;
  String result = '';
  bool resultOk = true;
  KartSetup setup;

  bool get ready => ssid.isNotEmpty && pilotId > 0;

  factory Kart.fromJson(Map<String, dynamic> j) {
    final st = j['setup'];
    return Kart(
      id: _s(j['id']), number: _i(j['number'], 1), pilotId: _i(j['pilotId']), pilotName: _s(j['pilotName']), ssid: _s(j['ssid']), bssid: _s(j['bssid']), assetId: _i(j['assetId'], -1),
      setup: st is Map ? KartSetup.fromJson(Map<String, dynamic>.from(st)) : null,
    )
      ..result = _s(j['result'])
      ..resultOk = j['resultOk'] != false;
  }
  Map<String, dynamic> toJson() => {'id': id, 'number': number, 'pilotId': pilotId, 'pilotName': pilotName, 'ssid': ssid, 'bssid': bssid, 'assetId': assetId, 'result': result, 'resultOk': resultOk, 'setup': setup.toJson()};
}

/// Un turno presente sul MyChron.
class AimSession {
  const AimSession(this.name, this.size, this.recorded, this.laps, this.track);
  final String name, recorded, track;
  final int size, laps;
  factory AimSession.fromJson(Map<String, dynamic> j) => AimSession(_s(j['name']), _i(j['size']), _s(j['recorded']), _i(j['laps']), _s(j['track']));
  String key(String ssid) => '$ssid|$name|$recorded|$size';
}

/// Un turno scaricato che aspetta di arrivare sul portale.
class QueueItem {
  QueueItem({required this.path, required this.name, required this.recorded, required this.kartId, required this.kartNumber, required this.pilotId, required this.pilotName, required this.ssid, required this.sentKey, this.assetId, this.setup, this.error = '', this.blocked = false});
  final String path, name, recorded, kartId, pilotName, ssid, sentKey;
  final int kartNumber, pilotId;
  final int? assetId; // fissato allo scarico: cambiare kart dopo non sposta i turni in attesa
  final KartSetup? setup;
  String error;
  bool blocked; // il portale lo ha rifiutato: non si riprova da solo

  factory QueueItem.fromJson(Map<String, dynamic> j) {
    final st = j['setup'];
    return QueueItem(
      path: _s(j['path']), name: _s(j['name']), recorded: _s(j['recorded']), kartId: _s(j['kartId']), kartNumber: _i(j['kartNumber'], 1), pilotId: _i(j['pilotId']), pilotName: _s(j['pilotName']), ssid: _s(j['ssid']), sentKey: _s(j['sentKey']), assetId: j['assetId'] is num ? _i(j['assetId']) : null,
      setup: st is Map ? KartSetup.fromJson(Map<String, dynamic>.from(st)) : null, error: _s(j['error']), blocked: j['blocked'] == true,
    );
  }
  Map<String, dynamic> toJson() => {'path': path, 'name': name, 'recorded': recorded, 'kartId': kartId, 'kartNumber': kartNumber, 'pilotId': pilotId, 'pilotName': pilotName, 'ssid': ssid, 'sentKey': sentKey, 'assetId': assetId, 'setup': setup?.toJson(), 'error': error, 'blocked': blocked};
}

// ------------------------------------------------------------------ risposte del portale

class SessionRow {
  const SessionRow({required this.id, required this.track, required this.best, required this.at, required this.driver, required this.condition, required this.hasSetup, this.kart = ''});
  final int id, best;
  final String track, at, driver, condition, kart;
  final bool hasSetup;
  factory SessionRow.fromJson(Map<String, dynamic> j) => SessionRow(id: _i(j['id']), track: _s(j['track']), best: _i(j['best']), at: _s(j['at']), driver: _s(j['driver']), condition: _s(j['condition']), hasSetup: j['setup'] == true, kart: _s(j['kart']));
}

class Advice {
  const Advice(this.title, this.todo, this.why, this.conf);
  final String title, todo, why, conf;
  static Advice? from(Object? j) => j is Map ? Advice(_s(j['title']), _s(j['do']), _s(j['why']), _s(j['conf'])) : null;
}

class Corner {
  const Corner({required this.n, required this.dir, required this.vmin, required this.vexit, required this.loss, required this.apex, required this.z0, required this.z1, required this.ref, required this.advice});
  final int n, apex, z0, z1;
  final String dir;
  final double vmin, vexit;
  final double? loss, ref;
  final Advice? advice;
  factory Corner.fromJson(Map<String, dynamic> j) => Corner(n: _i(j['n']), dir: _s(j['dir']), vmin: _d(j['vmin']) ?? 0, vexit: _d(j['vexit']) ?? 0, loss: _d(j['loss']), apex: _i(j['apex']), z0: _i(j['z0']), z1: _i(j['z1']), ref: _d(j['ref']), advice: Advice.from(j['advice']));
}

/// Velocità e tempo di un giro, un punto ogni [Trace.step] metri.
class LapLine {
  const LapLine(this.label, this.n, this.v, this.t);
  final String label;
  final int n;
  final List<double> v, t;
}

class Trace {
  const Trace(this.step, this.lat, this.lon, this.phase, this.laps);
  final double step;
  final List<double> lat, lon;
  final String phase; // b frenata, a percorrenza, g gas
  final List<LapLine> laps;
  int get length => lat.length;

  static List<double> doubles(Object? v) => v is List ? [for (final e in v) e is num ? e.toDouble() : 0.0] : const [];
  static Trace? from(Object? j) {
    if (j is! Map) return null;
    final t = Trace(_d(j['step']) ?? 2, doubles(j['lat']), doubles(j['lon']), _s(j['phase']), [
      for (final l in _maps(j['laps'])) LapLine('Giro ${_i(l['n'])}', _i(l['n']), doubles(l['v']), doubles(l['t'])),
    ]);
    return t.length < 10 || t.lon.length != t.length || t.phase.length < t.length ? null : t;
  }
}

class Mod {
  const Mod({required this.area, required this.title, required this.from, required this.to, required this.why, required this.check, required this.conf});
  final String area, title, from, to, why, check, conf;
  factory Mod.fromJson(Map<String, dynamic> j) => Mod(area: _s(j['area']), title: _s(j['title']), from: _s(j['from']), to: _s(j['to']), why: _s(j['why']), check: _s(j['check']), conf: _s(j['conf']));
}

class LapRow {
  const LapRow(this.n, this.ms, this.type);
  final int n, ms;
  final String type;
}

class SessionDetail {
  SessionDetail(Map<String, dynamic> j)
      : id = _i(j['id']), track = _s(j['track']), driver = _s(j['driver']), driverId = _i(j['driver_id']), kart = _s(j['kart']), kartId = _i(j['kart_id']), at = _s(j['at']), notice = _s(j['notice']), ok = j['ok'] == true, reason = _s(j['reason']),
        best = _i(j['best']), bestLap = _i(j['best_lap']), consistency = _i(j['consistency']), used = _i(j['used']), ideal = _d(j['ideal']), gain = _d(j['gain']), pace = _s(j['pace']), feel = _s(j['feel']),
        feels = [for (final f in _maps(j['feels'])) (key: _s(f['key']), label: _s(f['label']))],
        laps = [for (final l in _maps(j['laps'])) LapRow(_i(l['n']), _i(l['ms']), _s(l['type']))],
        corners = [for (final c in _maps(j['corners'])) Corner.fromJson(c)],
        priorities = [for (final p in (j['priorities'] is List ? j['priorities'] as List : const [])) _i(p)],
        setup = j['setup'] is Map ? Map<String, dynamic>.from(j['setup'] as Map) : null,
        engine = j['engine'] is Map ? Map<String, dynamic>.from(j['engine'] as Map) : const {},
        trace = Trace.from(j['trace']) {
    final a = j['advice'];
    if (a is Map) {
      gate = _s(a['gate']); compare = _s(a['compare']);
      mods = [for (final m in _maps(a['items'])) Mod.fromJson(m)];
      missing = [for (final m in (a['missing'] is List ? a['missing'] as List : const [])) _s(m)];
    }
    final r = j['reference'];
    if (r is Map) {
      refGap = _d(r['gap']);
      reference = LapLine('${_s(r['name'])}, ${_ms(_i(r['best']))}', -1, Trace.doubles(r['v']), Trace.doubles(r['t']));
    }
  }
  static String _ms(int ms) => '${ms ~/ 60000 > 0 ? '${ms ~/ 60000}:' : ''}${((ms % 60000) / 1000).toStringAsFixed(3).padLeft(ms >= 60000 ? 6 : 0, '0')}';

  final int id, best, bestLap, consistency, used, driverId, kartId;
  final String track, driver, kart, at, notice, reason, pace, feel;
  final bool ok;
  final double? ideal, gain;
  final List<({String key, String label})> feels;
  final List<LapRow> laps;
  final List<Corner> corners;
  final List<int> priorities;
  final Map<String, dynamic>? setup;
  final Map<String, dynamic> engine;
  final Trace? trace;
  String gate = '', compare = '';
  List<Mod> mods = const [];
  List<String> missing = const [];
  double? refGap;
  LapLine? reference;

  LapLine? get bestLine { for (final l in trace?.laps ?? const <LapLine>[]) { if (l.n == bestLap) return l; } return null; }
  double? engineValue(String k) => _d(engine[k]);
  List<Map<String, dynamic>> get engineNotes => _maps(engine['notes']);
}
