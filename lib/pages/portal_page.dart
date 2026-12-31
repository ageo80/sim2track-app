import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Porta alla scheda Portale, sulla pagina indicata.
void openPortal(BuildContext context, String path) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  app.showPortal(path);
}

/// Il portale come pagina integrata. Si carica alla prima apertura della scheda e poi resta pronto.
class PortalPage extends StatefulWidget {
  const PortalPage({super.key, required this.active});
  final bool active;
  @override
  State<PortalPage> createState() => _PortalPageState();
}

class _PortalPageState extends State<PortalPage> {
  bool _started = false;
  int _build = 0, _progress = 0;
  String _error = '';

  @override
  void initState() {
    super.initState();
    app.native.onPortal = _onEvent;
    app.addListener(_follow);
    _sync();
  }

  @override
  void didUpdateWidget(PortalPage old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    app.removeListener(_follow);
    app.native.onPortal = null;
    super.dispose();
  }

  void _sync() {
    if (_started) unawaited(app.native.portalVisible(widget.active));
    if (widget.active) _started = true;
  }

  /// Richiesta di una pagina precisa. Se la vista non esiste ancora, parte già da lì.
  void _follow() {
    final path = app.portalPath;
    if (path == null || !_started) return;
    app.portalPath = null;
    if (_error.isNotEmpty) setState(() => _error = '');
    unawaited(app.native.portalOpen('${app.base}$path'));
  }

  void _onEvent(String state, Object? value) {
    if (!mounted) return;
    switch (state) {
      case 'note': toast(context, '$value');
      case 'gone': setState(() { _build++; _progress = 0; });
      case 'error': setState(() { _error = '$value'; _progress = 100; });
      case 'ready': setState(() { _error = ''; _progress = 100; });
      default: setState(() => _progress = (value as num?)?.toInt() ?? 0);
    }
  }

  String _firstUrl() {
    final p = app.portalPath ?? AppState.portalHome;
    app.portalPath = null;
    return '${app.base}$p';
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return const SizedBox.shrink();
    return Stack(children: [
      Positioned.fill(child: _PortalWeb(key: ValueKey(_build), url: _firstUrl)),
      if (_progress < 100) Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(value: _progress < 5 ? null : _progress / 100, minHeight: 3, backgroundColor: Colors.transparent, color: S2T.primary, semanticsLabel: 'Caricamento della pagina')),
      if (_error.isNotEmpty)
        Positioned.fill(
          child: ColoredBox(
            color: S2T.bg,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off, size: 44, color: S2T.muted),
                  const SizedBox(height: 14),
                  Text(_error, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
                  const SizedBox(height: 18),
                  FilledButton(onPressed: () { setState(() { _error = ''; _progress = 0; }); unawaited(app.native.portalReload()); }, child: const Text('Riprova')),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// La vista Android. L'indirizzo iniziale si legge una sola volta, quando nasce.
class _PortalWeb extends StatefulWidget {
  const _PortalWeb({super.key, required this.url});
  final String Function() url;
  @override
  State<_PortalWeb> createState() => _PortalWebState();
}

class _PortalWebState extends State<_PortalWeb> {
  late final String _url = widget.url();
  @override
  Widget build(BuildContext context) => AndroidView(
        viewType: 'sim2track/portale',
        creationParams: {'url': _url, 'version': appVersion},
        creationParamsCodec: const StandardMessageCodec(),
        gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)},
      );
}
