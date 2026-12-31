import 'package:flutter/services.dart';

import 'models.dart';

/// Errore già scritto per chi usa l'app.
class AppError implements Exception {
  const AppError(this.message, {this.code = 0, this.offline = false, this.cancelled = false});
  final String message;
  final int code;
  final bool offline, cancelled;
  @override
  String toString() => message;
}

class WifiNet {
  const WifiNet(this.ssid, this.bssid, this.level);
  final String ssid, bssid;
  final int level;
  bool get isAim => ssid.toLowerCase().startsWith('aim');
}

/// Chiamate alla parte Android (MainActivity.java).
class Native {
  Native() {
    _ch.setMethodCallHandler((c) async {
      final a = c.arguments;
      if (c.method == 'portal' && a is Map) onPortal?.call(a['state'] as String, a['value']);
      if (c.method == 'progress' && a is Map) onProgress?.call(a['kind'] as String, (a['done'] as num).toInt(), (a['total'] as num).toInt());
    });
  }
  static const _ch = MethodChannel('sim2track/native');
  void Function(String kind, int done, int total)? onProgress;
  void Function(String state, Object? value)? onPortal;

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw AppError(e.message ?? 'Errore del telefono', cancelled: e.code == 'cancelled');
    }
  }

  Future<String> init() async => await _call<String>('init') ?? '';

  Future<List<WifiNet>> scan() async {
    final r = await _call<List<Object?>>('scan') ?? const [];
    final l = [for (final e in r) if (e is Map) WifiNet(e['ssid'] as String, (e['bssid'] as String?) ?? '', (e['level'] as num).toInt())];
    l.sort((a, b) => a.isAim == b.isAim ? b.level.compareTo(a.level) : (a.isAim ? -1 : 1));
    return l;
  }

  Future<List<AimSession>> connect(String ssid, String bssid, {bool current = false}) async {
    final r = await _call<List<Object?>>('connect', {'ssid': ssid, 'bssid': bssid, 'current': current}) ?? const [];
    return [for (final e in r) if (e is Map) AimSession.fromJson(Map<String, dynamic>.from(e))];
  }

  Future<void> download(AimSession s, String path) => _call<bool>('download', {'name': s.name, 'size': s.size, 'path': path});
  Future<void> disconnect() => _call<bool>('disconnect');
  Future<void> cancel() => _call<bool>('cancel');
  Future<void> keepScreen(bool on) => _call<bool>('keepScreen', on);
  // Il portale dentro l'app (PortalView.java)
  Future<void> portalOpen(String url) => _call<bool>('portalOpen', url);
  Future<void> portalReload() => _call<bool>('portalReload');
  Future<bool> portalBack() async => await _call<bool>('portalBack') ?? false;
  Future<void> portalVisible(bool on) => _call<bool>('portalVisible', on);
  Future<void> portalForget() => _call<bool>('portalForget');

  /// Browser del telefono: serve per scaricare l'aggiornamento.
  Future<void> openUrl(String url) => _call<bool>('openUrl', url);

  Future<({String name, String path, int size})?> pickFile() async {
    final r = await _call<Map<Object?, Object?>>('pickFile');
    return r == null ? null : (name: r['name'] as String, path: r['path'] as String, size: (r['size'] as num).toInt());
  }

  Future<({int code, String body})> http(String method, String url, Map<String, String> headers, {String? body, String? file}) async {
    try {
      final r = await _ch.invokeMethod<Map<Object?, Object?>>('http', {'method': method, 'url': url, 'headers': headers, 'body': body, 'file': file});
      return (code: (r!['code'] as num).toInt(), body: r['body'] as String);
    } on PlatformException {
      throw const AppError('Internet non disponibile. Riprova quando il telefono ha campo.', offline: true);
    }
  }
}
