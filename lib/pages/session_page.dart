import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/setup_form.dart';
import 'portal_page.dart';

/// Analisi di un turno: gli stessi calcoli della pagina "curva per curva" del portale.
class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.id, required this.title});
  final int id;
  final String title;
  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  final _cursor = ValueNotifier<int?>(null);
  SessionDetail? _d;
  String _error = '', _feel = '';
  bool _wait = false;
  int? _corner;
  int _compare = -2; // -2 da scegliere, -1 riferimento, 0 nessuno, altrimenti numero del giro

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _cursor.dispose(); super.dispose(); }

  Future<void> _load({String? feel}) async {
    final f = feel ?? _feel;
    setState(() { _wait = true; _error = ''; });
    try {
      final d = SessionDetail(await app.api('a=session&id=${widget.id}&feel=$f'));
      if (!mounted) return;
      setState(() {
        _d = d; _feel = f;
        if (_compare == -2) _compare = d.reference != null ? -1 : (_others(d).isEmpty ? 0 : _others(d).first.n);
      });
    } on AppError catch (e) {
      if (!mounted) return;
      if (_d == null) { setState(() => _error = e.message); } else { toast(context, e.message); }
    } finally {
      if (mounted) setState(() => _wait = false);
    }
  }

  Future<void> _moveKart(SessionDetail d) async {
    final id = await askFleetKart(context, d.driverId, title: 'Con quale kart è stato fatto?', selected: d.kartId);
    if (id == null || id == d.kartId) return;
    try {
      await app.moveSession(widget.id, id);
      await _load();
    } on AppError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  List<LapLine> _others(SessionDetail d) => [for (final l in d.trace?.laps ?? const <LapLine>[]) if (l.n != d.bestLap) l];

  LapLine? _other(SessionDetail d) {
    if (_compare == -1) return d.reference;
    for (final l in _others(d)) { if (l.n == _compare) return l; }
    return null;
  }

  void _pick(SessionDetail d, int n) {
    final c = d.corners.firstWhere((x) => x.n == n);
    setState(() => _corner = _corner == n ? null : n);
    _cursor.value = _corner == null ? null : c.apex;
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(backgroundColor: S2T.bg, title: Text(widget.title), actions: [
        IconButton(tooltip: 'Apri sul portale', icon: const Icon(Icons.public), onPressed: () => openPortal(context, '/hub/academy_giro.php?id=${widget.id}')),
      ]),
      body: d == null
          ? (_error.isEmpty ? const Center(child: CircularProgressIndicator()) : Padding(padding: const EdgeInsets.all(16), child: Notice(_error, title: 'Analisi non disponibile', action: 'Riprova', onAction: _load)))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text('${d.driver}, ${dateTimeIt(d.at)}', style: muted),
              if (app.fleetFor(d.driverId).isNotEmpty)
                InkWell(
                  onTap: () => _moveKart(d),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(children: [
                      const Icon(Icons.garage_outlined, size: 20, color: S2T.muted),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d.kart.isEmpty ? 'Kart da scegliere' : d.kart, style: TextStyle(fontSize: 16, color: d.kart.isEmpty ? S2T.warn : S2T.text))),
                      const Text('Cambia', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: S2T.primary)),
                    ]),
                  ),
                ),
              const SizedBox(height: 14),
              if (d.notice.isNotEmpty) Section(child: Text(d.notice)),
              _times(d),
              if (!d.ok) Section(title: 'Analisi non disponibile', child: Text(d.reason, style: muted)) else ..._analysis(d),
              _lapsSection(d),
            ]),
    );
  }

  Widget _times(SessionDetail d) {
    final gain = d.gain;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (gain != null && gain > 0.005) Text('Hai già nelle mani ${it(gain, 2)} s in meno.', style: h1),
        const SizedBox(height: 14),
        Wrap(spacing: 28, runSpacing: 14, children: [
          Metric('Miglior giro', lapTime(d.best), color: S2T.best, size: 44, note: d.bestLap > 0 ? 'giro ${d.bestLap}' : ''),
          if (d.ideal != null) Metric('Giro ideale', lapTime((d.ideal! * 1000).round()), size: 44, note: 'dai tuoi passaggi'),
          if (d.consistency > 0) Metric('Costanza', '±${it(d.consistency / 1000, 2)}', unit: 's'),
          if (d.refGap != null) Metric('Dal migliore qui', signed(d.refGap!), unit: 's', note: d.reference?.label ?? ''),
        ]),
      ]),
    );
  }

  List<Widget> _analysis(SessionDetail d) {
    final t = d.trace, best = d.bestLine;
    final mx = d.corners.fold(0.05, (double m, c) => (c.loss ?? 0) > m ? c.loss! : m);
    return [
      if (t != null)
        Section(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TrackMap(trace: t, corners: d.corners, cursor: _cursor, selected: _corner, onCorner: (n) => _pick(d, n)),
          const SizedBox(height: 10),
          const Wrap(spacing: 18, runSpacing: 4, children: [_Key(S2T.brake, 'Frenata'), _Key(S2T.apex, 'Percorrenza'), _Key(S2T.gas, 'Gas')]),
        ])),
      Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, 10), child: Text(d.priorities.length > 1 ? 'Prossimo turno: ${d.priorities.length} cose da fare' : 'Prossimo turno', style: h2)),
      if (d.priorities.isEmpty) Section(child: Text(d.used >= 4 ? 'Le curve sono tutte ripetute entro 0,03 s: il margine ora è nel confronto con un pilota più veloce o nell’assetto.' : 'Fai almeno 4 giri consecutivi senza traffico e ricarica il turno.', style: muted)),
      for (final n in d.priorities) for (final c in d.corners) if (c.n == n) _priority(d, c),
      if (t != null && best != null)
        Section(
          title: 'Velocità lungo il giro',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SpeedChart(best: best, other: _other(d), step: t.step, corners: d.corners, cursor: _cursor, selected: _corner),
            const SizedBox(height: 14),
            const Text('Confronta con', style: TextStyle(color: S2T.muted, fontSize: 14)),
            const SizedBox(height: 4),
            Choices<int>(items: {if (d.reference != null) -1: d.reference!.label, for (final l in _others(d)) l.n: 'Giro ${l.n}', 0: 'Nessuno'}, selected: _compare, onPick: (v) => setState(() => _compare = v)),
          ]),
        ),
      Section(
        title: 'Tutte le curve', subtitle: 'Tempo perso in media a ogni giro rispetto ai tuoi passaggi migliori.',
        child: Column(children: [
          for (final c in d.corners)
            InkWell(
              onTap: () => _pick(d, c.n),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  SizedBox(width: 30, child: Text('${c.n}', style: numStyle(24, color: c.n == _corner ? S2T.primary : S2T.text))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${c.vmin.round()} km/h alla corda, ${c.vexit.round()} in uscita', style: const TextStyle(fontSize: 15)),
                      const SizedBox(height: 5),
                      if (c.loss != null) LinearProgressIndicator(value: (c.loss! / mx).clamp(0.0, 1.0), minHeight: 5, color: S2T.bad, backgroundColor: S2T.raised),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(width: 62, child: Text(c.loss == null ? 'n.d.' : '${it(c.loss!, 2)} s', textAlign: TextAlign.right, style: numStyle(20))),
                ]),
              ),
            ),
        ]),
      ),
      _setup(d),
      _engine(d),
    ];
  }

  Widget _priority(SessionDetail d, Corner c) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: c.n == _corner ? S2T.raised : S2T.surface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _pick(d, c.n),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Curva ${c.n}', style: const TextStyle(fontSize: 16, color: S2T.muted))),
                  if (c.loss != null) Text('${it(c.loss!, 2)} s a giro', style: numStyle(20, color: S2T.bad)),
                ]),
                if (c.advice != null) ...[
                  const SizedBox(height: 4),
                  Text(c.advice!.title, style: h2),
                  const SizedBox(height: 6),
                  Text(c.advice!.todo, style: const TextStyle(fontSize: 16, height: 1.45)),
                  if (c.advice!.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(c.advice!.why, style: muted)),
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('Affidabilità ${c.advice!.conf}', style: muted)),
                ],
              ]),
            ),
          ),
        ),
      );

  Widget _setup(SessionDetail d) => Section(
        title: 'Assetto: cosa provare', subtitle: d.gate,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (d.used >= 4) ...[
            const Text('Come si comporta il kart?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            AbsorbPointer(absorbing: _wait, child: Choices<String>(items: {for (final f in d.feels) f.key: f.label}, selected: _feel, onPick: (v) => _load(feel: v == _feel ? '' : v))),
            SizedBox(height: 18, child: _wait ? const Center(child: LinearProgressIndicator(minHeight: 3)) : null),
          ],
          for (final m in d.mods)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${m.area}, affidabilità ${m.conf}', style: muted),
                Text(m.title, style: h2),
                const SizedBox(height: 4),
                Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (m.from.isNotEmpty) Text(m.from, style: numStyle(24, color: S2T.muted, weight: FontWeight.w500).copyWith(decoration: TextDecoration.lineThrough)),
                  Text(m.to, style: numStyle(30, color: S2T.mint)),
                ]),
                const SizedBox(height: 6),
                Text(m.why, style: const TextStyle(fontSize: 16, height: 1.45)),
                const SizedBox(height: 4),
                Text(m.check, style: muted),
              ]),
            ),
          if (d.mods.isEmpty && d.used >= 4) const Padding(padding: EdgeInsets.only(bottom: 14), child: Text('I dati non indicano modifiche. Se senti che qualcosa non va, scegli sopra come si comporta il kart.')),
          if (d.compare.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(d.compare)),
          for (final m in d.missing) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(m, style: muted)),
          OutlinedButton(
            onPressed: () async {
              final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SessionSetupPage(detail: d)));
              if ((ok ?? false) && mounted) await _load();
            },
            child: Text(d.setup == null ? 'Compila la scheda di questo turno' : 'Modifica la scheda di questo turno'),
          ),
          const SizedBox(height: 12),
          const Text('Sono punti di partenza: contano telaio, gomme e regolamento di categoria. Parlane con il tuo meccanico.', style: muted),
        ]),
      );

  Widget _engine(SessionDetail d) {
    Widget? m(String k, String label, String unit, [int dec = 0]) { final v = d.engineValue(k); return v == null ? null : Metric(label, k == 'rpm' ? thousands(v.round()) : it(v, dec), unit: unit); }
    final v = [m('rpm', 'Giri massimi', ''), m('water', 'Acqua media', '°C'), m('egt', 'Scarico massimo', '°C'), m('cht', 'Testa massima', '°C'), m('lat', 'Laterale', 'g', 1)].whereType<Metric>().toList();
    if (v.isEmpty && d.engineNotes.isEmpty) return const SizedBox.shrink();
    return Section(
      title: 'Motore',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 26, runSpacing: 14, children: v),
        for (final n in d.engineNotes)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${n['title'] ?? ''}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: n['level'] == 'warn' ? S2T.warn : S2T.text)),
              const SizedBox(height: 3),
              Text('${n['text'] ?? ''}', style: muted),
            ]),
          ),
      ]),
    );
  }

  /// 15958 diventa 15.958
  static String thousands(int v) => v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');

  Widget _lapsSection(SessionDetail d) => d.laps.isEmpty
      ? const SizedBox.shrink()
      : Section(
          title: 'Giri', subtitle: d.pace,
          child: Column(children: [
            for (final l in d.laps)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  SizedBox(width: 72, child: Text('Giro ${l.n}', style: const TextStyle(color: S2T.muted, fontSize: 15))),
                  Expanded(child: Text(lapTime(l.ms), style: numStyle(22, color: l.type == 'best' ? S2T.best : l.type == 'valid' ? S2T.text : S2T.muted))),
                  Text(switch (l.type) { 'best' => 'migliore', 'out' => 'uscita box', 'in' => 'non completato', _ => signed((l.ms - d.best) / 1000) }, style: muted),
                ]),
              ),
          ]),
        );
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 18, height: 5, color: color), const SizedBox(width: 6), Text(label, style: const TextStyle(fontSize: 14))]);
}

/// Scheda assetto di un turno già sul portale.
class SessionSetupPage extends StatefulWidget {
  const SessionSetupPage({super.key, required this.detail});
  final SessionDetail detail;
  @override
  State<SessionSetupPage> createState() => _SessionSetupPageState();
}

class _SessionSetupPageState extends State<SessionSetupPage> {
  late final _s = KartSetup.fromJson(widget.detail.setup ?? const {});
  bool _wait = false;

  Future<void> _save() async {
    setState(() => _wait = true);
    try {
      await app.api('a=setup&id=${widget.detail.id}', post: _s.toJson());
      if (mounted) Navigator.pop(context, true);
    } on AppError catch (e) {
      if (mounted) { setState(() => _wait = false); toast(context, e.message); }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: S2T.bg, title: const Text('Scheda del turno')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          if (widget.detail.setup == null) const Padding(padding: EdgeInsets.only(bottom: 14), child: Text('Sono valori di partenza: controllali tutti prima di salvare.', style: TextStyle(color: S2T.warn, fontSize: 16))),
          SetupForm(setup: _s, onChanged: () {}),
        ]),
        bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: FilledButton(onPressed: _wait ? null : _save, child: Text(_wait ? 'Salvo...' : 'Salva la scheda')))),
      );
}
