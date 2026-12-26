import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'common.dart';

/// Campi della scheda assetto: gli stessi del Pit-Pad e del portale.
class SetupForm extends StatefulWidget {
  const SetupForm({super.key, required this.setup, required this.onChanged});
  final KartSetup setup;
  final VoidCallback onChanged;
  @override
  State<SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends State<SetupForm> {
  KartSetup get s => widget.setup;
  late final _hubs = TextEditingController(text: s.hubs);
  late final _tires = TextEditingController(text: s.tires);
  late final _torsion = TextEditingController(text: s.torsion);
  late final _notes = TextEditingController(text: s.notes);

  @override
  void dispose() {
    for (final c in [_hubs, _tires, _torsion, _notes]) { c.dispose(); }
    super.dispose();
  }

  void _set(VoidCallback f) { setState(f); widget.onChanged(); }
  double _bar(double v, int d) => (((v + d * 0.01) * 100).round() / 100).clamp(0.30, 2.00).toDouble();

  Widget _pair(Widget a, Widget b) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 16), Expanded(child: b)]),
      );

  Widget _text(String label, TextEditingController c, void Function(String) save, {String hint = '', int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c, maxLines: lines, minLines: 1, maxLength: lines > 1 ? 500 : 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), counterText: ''),
          onChanged: (v) { save(v.trim()); widget.onChanged(); },
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Section(
          title: 'Pista e rapporto',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Choices<String>(items: {for (final t in KartSetup.tracks) t: t}, selected: s.track, onPick: (v) => _set(() => s.track = v)),
            const SizedBox(height: 16),
            _pair(
              NumberStepper(label: 'Pignone', value: '${s.pinion}', onStep: (d) => _set(() => s.pinion = (s.pinion + d).clamp(8, 20).toInt())),
              NumberStepper(label: 'Corona', value: '${s.crown}', onStep: (d) => _set(() => s.crown = (s.crown + d).clamp(50, 110).toInt())),
            ),
            Text('Rapporto ${it(s.crown / s.pinion, 2)}', style: muted),
          ]),
        ),
        Section(
          title: 'Pressioni a caldo, bar',
          child: Column(children: [
            _pair(
              NumberStepper(label: 'Anteriore sinistra', value: it(s.fl, 2), onStep: (d) => _set(() => s.fl = _bar(s.fl, d))),
              NumberStepper(label: 'Anteriore destra', value: it(s.fr, 2), onStep: (d) => _set(() => s.fr = _bar(s.fr, d))),
            ),
            _pair(
              NumberStepper(label: 'Posteriore sinistra', value: it(s.rl, 2), onStep: (d) => _set(() => s.rl = _bar(s.rl, d))),
              NumberStepper(label: 'Posteriore destra', value: it(s.rr, 2), onStep: (d) => _set(() => s.rr = _bar(s.rr, d))),
            ),
          ]),
        ),
        Section(
          title: 'Telaio',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            NumberStepper(label: 'Carreggiata posteriore, mm', value: '${s.width}', onStep: (d) => _set(() => s.width = (s.width + d * 5).clamp(1200, 1400).toInt())),
            const SizedBox(height: 16),
            const Text('Assale', style: TextStyle(color: S2T.muted, fontSize: 14)),
            const SizedBox(height: 6),
            Choices<String>(items: {for (final a in {...KartSetup.axles, s.axle}) a: a}, selected: s.axle, onPick: (v) => _set(() => s.axle = v)),
            const SizedBox(height: 16),
            _text('Gomme', _tires, (v) => s.tires = v, hint: 'Vega Bianco'),
            _text('Mozzi', _hubs, (v) => s.hubs = v, hint: 'Magnesio 95 mm'),
            _text('Barra di torsione', _torsion, (v) => s.torsion = v, hint: 'Piatta orizzontale'),
            _text('Note', _notes, (v) => s.notes = v, lines: 4),
          ]),
        ),
      ]);
}
