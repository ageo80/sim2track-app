import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

void toast(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

Future<bool> confirm(BuildContext context, String title, String text, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title, style: h2),
        content: Text(text, style: muted),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Con quale kart è stato fatto il turno. null = chiuso senza scegliere, 0 = nessuno.
Future<int?> askFleetKart(BuildContext context, int pilotId, {required String title, int? selected}) => showModalBottomSheet<int>(
      context: context, backgroundColor: S2T.surface, isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.75),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 16), children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(title, style: h2)),
            const Padding(padding: EdgeInsets.fromLTRB(20, 4, 20, 8), child: Text('Le ore motore si contano su questo kart.', style: muted)),
            for (final f in app.fleetFor(pilotId))
              ListTile(
                minTileHeight: 60,
                leading: SizedBox(width: 44, child: f.number > 0 ? Text('${f.number}', style: numStyle(28)) : const Icon(Icons.sports_motorsports_outlined, color: S2T.muted)),
                title: Text(f.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                trailing: f.id == selected ? const Icon(Icons.check, color: S2T.mint) : null,
                onTap: () => Navigator.pop(c, f.id),
              ),
            ListTile(minTileHeight: 60, leading: const SizedBox(width: 44, child: Icon(Icons.block, color: S2T.muted)), title: const Text('Nessuno di questi'), trailing: selected == 0 ? const Icon(Icons.check, color: S2T.mint) : null, onTap: () => Navigator.pop(c, 0)),
          ]),
        ),
      ),
    );

/// Riquadro con titolo.
class Section extends StatelessWidget {
  const Section({super.key, this.title, this.subtitle, required this.child});
  final String? title, subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Material(
          color: S2T.surface,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title!, style: h2),
              if (subtitle != null && subtitle!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: muted)),
              if (title != null) const SizedBox(height: 12),
              child,
            ]),
          ),
        ),
      );
}

/// Valore con etichetta sopra.
class Metric extends StatelessWidget {
  const Metric(this.label, this.value, {super.key, this.unit = '', this.note = '', this.color = S2T.text, this.size = 32});
  final String label, value, unit, note;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: const TextStyle(color: S2T.muted, fontSize: 14)),
        const SizedBox(height: 2),
        Text.rich(TextSpan(children: [
          TextSpan(text: value, style: numStyle(size, color: color)),
          if (unit.isNotEmpty) TextSpan(text: ' $unit', style: const TextStyle(color: S2T.muted, fontSize: 14)),
        ])),
        if (note.isNotEmpty) Text(note, style: const TextStyle(color: S2T.muted, fontSize: 13)),
      ]);
}

/// Pulsanti meno e più, utilizzabili con i guanti sottili. Tenendo premuto il valore scorre.
class NumberStepper extends StatelessWidget {
  const NumberStepper({super.key, required this.label, required this.value, required this.onStep});
  final String label, value;
  final void Function(int direction) onStep;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: S2T.muted, fontSize: 14)),
        const SizedBox(height: 6),
        Row(children: [
          _RepeatButton(icon: Icons.remove, tooltip: '$label, diminuisci', onFire: () => onStep(-1)),
          Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(value, style: numStyle(30))))),
          _RepeatButton(icon: Icons.add, tooltip: '$label, aumenta', onFire: () => onStep(1)),
        ]),
      ]);
}

class _RepeatButton extends StatefulWidget {
  const _RepeatButton({required this.icon, required this.tooltip, required this.onFire});
  final IconData icon;
  final String tooltip;
  final VoidCallback onFire;
  @override
  State<_RepeatButton> createState() => _RepeatButtonState();
}

class _RepeatButtonState extends State<_RepeatButton> {
  Timer? _timer;
  void _stop() { _timer?.cancel(); _timer = null; }
  @override
  void dispose() { _stop(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.tooltip,
        excludeSemantics: true,
        onTap: widget.onFire,
        child: GestureDetector(
          onLongPressStart: (_) => _timer = Timer.periodic(const Duration(milliseconds: 90), (_) => widget.onFire()),
          onLongPressEnd: (_) => _stop(),
          onLongPressCancel: _stop,
          child: Material(
            color: S2T.raised,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(borderRadius: BorderRadius.circular(10), onTap: widget.onFire, child: SizedBox(width: 48, height: 48, child: Icon(widget.icon, color: S2T.text))),
          ),
        ),
      );
}

/// Scelta singola tra poche voci.
class Choices<T> extends StatelessWidget {
  const Choices({super.key, required this.items, required this.selected, required this.onPick});
  final Map<T, String> items;
  final T? selected;
  final void Function(T) onPick;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final e in items.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == selected,
            showCheckmark: false,
            backgroundColor: S2T.raised,
            selectedColor: S2T.primary,
            side: BorderSide.none,
            labelStyle: TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w500, color: e.key == selected ? const Color(0xFF0B1A25) : S2T.text),
            onSelected: (_) => onPick(e.key),
          ),
      ]);
}

/// Messaggio con azione, per elenchi vuoti ed errori.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.title, this.action, this.onAction});
  final String text;
  final String? title, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) Text(title!, style: h2),
          const SizedBox(height: 6),
          Text(text, style: muted),
          if (action != null) Padding(padding: const EdgeInsets.only(top: 14), child: OutlinedButton(onPressed: onAction, child: Text(action!))),
        ]),
      );
}
