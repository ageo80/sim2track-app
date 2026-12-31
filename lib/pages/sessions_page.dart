import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'session_page.dart';

/// Turni sul portale.
class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key});
  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  List<SessionRow> _rows = [];
  bool _wait = false, _more = false;
  String _error = '';
  int _driver = 0, _seen = -1, _turn = 0;

  @override
  void initState() { super.initState(); app.addListener(_changed); _load(); }
  @override
  void dispose() { app.removeListener(_changed); super.dispose(); }

  void _changed() { if (_seen != app.uploads && !app.busy) _load(); }

  Future<void> _load({bool next = false}) async {
    final turn = ++_turn;
    _seen = app.uploads;
    if (mounted) setState(() { _wait = true; _error = ''; });
    try {
      final j = await app.api('a=sessions&driver=$_driver${next && _rows.isNotEmpty ? '&before=${_rows.last.id}' : ''}');
      if (!mounted || turn != _turn) return;
      final l = [for (final e in j['sessions'] as List) SessionRow.fromJson(Map<String, dynamic>.from(e as Map))];
      setState(() { _rows = next ? [..._rows, ...l] : l; _more = j['more'] == true; });
    } on AppError catch (e) {
      if (mounted && turn == _turn) setState(() => _error = e.message);
    } finally {
      if (mounted && turn == _turn) setState(() => _wait = false);
    }
  }

  Future<void> _import() async {
    var p = app.pilots.isEmpty ? null : app.pilots.first;
    if (app.pilots.length > 1) {
      p = await showDialog<Pilot>(context: context, builder: (c) => SimpleDialog(title: const Text('Di chi è il turno?', style: h2), children: [for (final x in app.pilots) SimpleDialogOption(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14), onPressed: () => Navigator.pop(c, x), child: Text(x.name, style: const TextStyle(fontSize: 17)))]));
    }
    if (p == null || !mounted) return;
    int? asset;
    if (app.fleetFor(p.id).isNotEmpty) {
      asset = await askFleetKart(context, p.id, title: 'Con quale kart?', selected: p.kart);
      if (asset == null) return;
    }
    try {
      final ok = await app.importFile(p, assetId: asset);
      if (ok && mounted) toast(context, app.message);
    } on AppError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), physics: const AlwaysScrollableScrollPhysics(), children: [
          Row(children: [
            const Expanded(child: Text('Turni', style: h1)),
            TextButton.icon(onPressed: _import, icon: const Icon(Icons.upload_file), label: const Text('Carica un file')),
          ]),
          const SizedBox(height: 8),
          if (app.pilots.length > 1) Padding(padding: const EdgeInsets.only(bottom: 8), child: Choices<int>(items: {0: 'Tutti', for (final p in app.pilots) p.id: p.name}, selected: _driver, onPick: (v) { _driver = v; _load(); })),
          if (_error.isNotEmpty) Notice(_error, title: 'Turni non disponibili', action: 'Riprova', onAction: _load),
          if (_rows.isEmpty && !_wait && _error.isEmpty) const Notice('Scarica un turno dalla scheda Box: qui trovi tempi, curve e consigli.', title: 'Ancora nessun turno'),
          for (final r in _rows) _tile(r),
          if (_wait) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_more && !_wait) OutlinedButton(onPressed: () => _load(next: true), child: const Text('Mostra turni precedenti')),
        ]),
      );

  Widget _tile(SessionRow r) => InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SessionPage(id: r.id, title: r.track))),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: S2T.line))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.track, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('${dateTimeIt(r.at)}${app.isTeam ? ', ${r.driver}' : ''}${r.condition.isEmpty || r.condition == 'Asciutto' ? '' : ', ${r.condition.toLowerCase()}'}${r.kart.isEmpty ? '' : '\n${r.kart}'}', style: muted),
              ]),
            ),
            const SizedBox(width: 12),
            Text(lapTime(r.best), style: numStyle(28, color: r.best > 0 ? S2T.text : S2T.muted)),
          ]),
        ),
      );
}
