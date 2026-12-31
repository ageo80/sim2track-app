import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'kart_page.dart';
import 'settings_page.dart';

/// Il lavoro ai box: scaricare dal MyChron e inviare.
class BoxPage extends StatefulWidget {
  const BoxPage({super.key});
  @override
  State<BoxPage> createState() => _BoxPageState();
}

class _BoxPageState extends State<BoxPage> {
  @override
  void initState() { super.initState(); app.chooser = _choose; }
  @override
  void dispose() { app.chooser = null; super.dispose(); }

  Future<List<AimSession>?> _choose(Kart k, List<AimSession> all) async {
    if (!mounted) return null;
    return await showModalBottomSheet<List<AimSession>>(context: context, isScrollControlled: true, backgroundColor: S2T.surface, builder: (_) => _SessionPicker(kart: k, all: all));
  }

  /// Prima di scaricare ogni kart deve sapere a quale mezzo della flotta appartiene.
  Future<void> _sync(List<Kart> list, {bool current = false}) async {
    for (final k in list) {
      if (!app.needsAsset(k)) continue;
      final id = await askFleetKart(context, k.pilotId, title: 'Quale kart usa ${k.pilotName}?');
      if (id == null || !mounted) return;
      await app.pickAsset(k, id);
      if (!mounted) return;
    }
    await app.sync(list, current: current);
  }

  Future<void> _asset(Kart k) async {
    final id = await askFleetKart(context, k.pilotId, title: 'Quale kart usa ${k.pilotName}?', selected: app.assetFor(k));
    if (id != null) await app.pickAsset(k, id);
  }

  void _open(Kart k) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => KartPage(kart: k)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final ready = [for (final k in app.karts) if (k.ready) k];
          return Column(children: [
            Expanded(
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 16), children: [
                Row(children: [
                  Expanded(child: Text(app.ownerName, style: h1)),
                  IconButton(tooltip: 'Impostazioni', icon: const Icon(Icons.settings_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SettingsPage()))),
                ]),
                const SizedBox(height: 12),
                if (app.newVersion.isNotEmpty)
                  Section(
                    title: 'Disponibile la versione ${app.newVersion}',
                    subtitle: app.queue.isEmpty ? 'Scaricala dal portale e installala sopra questa.' : 'Prima invia i turni in attesa, poi scaricala dal portale.',
                    child: OutlinedButton(onPressed: app.queue.isEmpty ? () => app.native.openUrl('${app.base}${app.newUrl}').catchError((Object e) { if (context.mounted) toast(context, '$e'); }) : null, child: const Text('Scarica l’aggiornamento')),
                  ),
                if (app.busy || app.message.isNotEmpty) JobPanel(),
                if (app.queue.isNotEmpty && !app.busy) _QueuePanel(),
                for (final k in app.karts) _KartTile(kart: k, onOpen: () => _open(k), onAsset: () => _asset(k), onSync: (c) => _sync([k], current: c)),
                if (app.karts.isEmpty) const Notice('Aggiungi un kart e associa il suo MyChron.', title: 'Nessun kart'),
                Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: app.busy ? null : app.addKart, icon: const Icon(Icons.add), label: const Text('Aggiungi un kart'))),
              ]),
            ),
            if (app.busy)
              _Bottom(child: OutlinedButton(onPressed: app.cancel, child: const Text('Interrompi')))
            else if (ready.length > 1)
              _Bottom(child: FilledButton(onPressed: () => _sync(ready), child: Text('Scarica tutti i ${ready.length} kart'))),
          ]);
        },
      );
}

class _Bottom extends StatelessWidget {
  const _Bottom({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: SizedBox(width: double.infinity, child: child));
}

/// Avanzamento: una riga per fase. Non è const: deve ridisegnarsi a ogni passo.
class JobPanel extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  JobPanel({super.key});

  Widget _row(String label, int from, int to, {bool bytes = false}) {
    final p = app.phase.index, on = p >= from && p <= to, over = p > to;
    final known = on && bytes && app.total > 0 && app.phase != JobPhase.analyze;
    final v = over ? 1.0 : !on ? 0.0 : bytes ? (known ? app.done / app.total : null) : null;
    final note = over ? 'fatto' : !on ? '' : known ? '${kb(app.done)} di ${kb(app.total)}  ${(app.done * 100 / app.total).round()}%' : app.phase == JobPhase.analyze ? 'analisi in corso' : app.phase == JobPhase.choose ? 'in attesa' : 'in corso';
    final c = over ? S2T.ok : S2T.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 15, color: on || over ? S2T.text : S2T.muted))),
          Text(note, style: numStyle(17, color: over ? S2T.ok : S2T.text, weight: FontWeight.w500)),
        ]),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: app.phase == JobPhase.choose && on ? 0.5 : v, minHeight: 8, color: c, backgroundColor: S2T.raised, semanticsLabel: label),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Section(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(liveRegion: true, child: Text(app.message.isEmpty ? 'Preparo il collegamento' : app.message, style: const TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w500))),
          if (app.busy) ...[
            _row('Collegamento al MyChron', 0, 1),
            _row('Dal MyChron al telefono', 2, 2, bytes: true),
            _row('Dal telefono al portale', 3, 4, bytes: true),
          ],
        ]),
      );
}

class _QueuePanel extends StatelessWidget {
  // ignore: prefer_const_constructors_in_immutables
  _QueuePanel();
  @override
  Widget build(BuildContext context) => Section(
        title: app.queue.length == 1 ? 'Un turno da inviare' : '${app.queue.length} turni da inviare',
        subtitle: 'Sono salvati sul telefono.',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final q in app.queue)
            Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${q.pilotName}, ${q.recorded.isEmpty ? q.name : dateTimeIt(q.recorded)}', style: const TextStyle(fontSize: 16)),
                    if (q.error.isNotEmpty) Text(q.error, style: TextStyle(fontSize: 14, height: 1.35, color: q.blocked ? S2T.bad : S2T.muted)),
                  ]),
                ),
              ),
              IconButton(
                tooltip: 'Elimina dal telefono', icon: const Icon(Icons.delete_outline, color: S2T.muted),
                onPressed: () async {
                  if (await confirm(context, 'Eliminare questo turno?', 'Non è ancora sul portale. Potrai riscaricarlo finché resta nel MyChron.', 'Elimina')) await app.removeQueued(q);
                },
              ),
            ]),
          const SizedBox(height: 8),
          FilledButton(onPressed: () => app.flushQueue(retryBlocked: true), child: const Text('Invia adesso')),
        ]),
      );
}

class _KartTile extends StatelessWidget {
  const _KartTile({required this.kart, required this.onOpen, required this.onAsset, required this.onSync});
  final Kart kart;
  final VoidCallback onOpen, onAsset;
  final void Function(bool current) onSync;
  @override
  Widget build(BuildContext context) {
    final k = kart, active = app.busyKart == k.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
      color: S2T.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: active ? S2T.primary : S2T.surface, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: app.busy ? null : onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 4, 8),
            child: Row(children: [
              ConstrainedBox(constraints: const BoxConstraints(minWidth: 52), child: Text('${k.number}', style: numStyle(44))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(k.pilotName.isEmpty ? 'Scegli il pilota' : k.pilotName, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
                  Text(k.ssid.isEmpty ? 'MyChron da associare' : k.ssid, style: TextStyle(fontSize: 15, color: k.ssid.isEmpty ? S2T.warn : S2T.muted)),
                ]),
              ),
              PopupMenuButton<String>(
                tooltip: 'Altre azioni', enabled: !app.busy,
                onSelected: (v) { if (v == 'edit') { onOpen(); } else { onSync(true); } },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Modifica kart')),
                  if (k.ready) const PopupMenuItem(value: 'current', child: Text('Usa il Wi-Fi già collegato')),
                ],
              ),
            ]),
          ),
        ),
        if (app.fleetFor(k.pilotId).isNotEmpty)
          InkWell(
            onTap: app.busy ? null : onAsset,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(children: [
                const Icon(Icons.garage_outlined, size: 22, color: S2T.muted),
                const SizedBox(width: 10),
                Expanded(child: Text(switch (app.assetFor(k)) { null => 'Scegli il kart della flotta', 0 => 'Nessun kart della flotta', final id => app.fleetKart(id)?.label ?? '' }, style: TextStyle(fontSize: 16, color: app.needsAsset(k) ? S2T.warn : S2T.text))),
                const Text('Cambia', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: S2T.primary)),
              ]),
            ),
          ),
        if (k.result.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(k.resultOk ? Icons.check : Icons.error_outline, size: 20, color: k.resultOk ? S2T.ok : S2T.warn),
              const SizedBox(width: 8),
              Expanded(child: Text(k.result, style: const TextStyle(fontSize: 15, height: 1.35))),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: k.ready
                ? FilledButton.icon(onPressed: app.busy ? null : () => onSync(false), icon: const Icon(Icons.download), label: const Text('Scarica e invia'))
                : OutlinedButton(onPressed: app.busy ? null : onOpen, child: const Text('Completa la configurazione')),
          ),
        ),
      ]),
      ),
    );
  }
}

class _SessionPicker extends StatefulWidget {
  const _SessionPicker({required this.kart, required this.all});
  final Kart kart;
  final List<AimSession> all;
  @override
  State<_SessionPicker> createState() => _SessionPickerState();
}

class _SessionPickerState extends State<_SessionPicker> {
  late final Set<int> _sel = {for (final (i, s) in widget.all.indexed) if (i < 6 && !app.sent.contains(s.key(widget.kart.ssid))) i};
  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 8), child: Text('Kart ${widget.kart.number}: turni sul MyChron', style: h2)),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true, itemCount: widget.all.length,
                itemBuilder: (_, i) {
                  final s = widget.all[i], sent = app.sent.contains(s.key(widget.kart.ssid));
                  return CheckboxListTile(
                    value: _sel.contains(i),
                    onChanged: (v) => setState(() { if (v ?? false) { _sel.add(i); } else { _sel.remove(i); } }),
                    title: Text(dateTimeIt(s.recorded)),
                    subtitle: Text('${s.track.isEmpty ? 'Pista non indicata' : s.track}, ${s.laps} giri, ${kb(s.size)}${sent ? '. Già inviato' : ''}', style: muted),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _sel.isEmpty ? null : () => Navigator.pop(context, [for (final (i, s) in widget.all.indexed) if (_sel.contains(i)) s]),
                  child: Text(_sel.length == 1 ? 'Scarica un turno' : 'Scarica ${_sel.length} turni'),
                ),
              ),
            ),
          ]),
        ),
      );
}
