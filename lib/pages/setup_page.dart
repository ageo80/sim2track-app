import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/setup_form.dart';

/// Scheda assetto di ogni kart, inviata insieme al turno.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  String _id = '';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (app.karts.isEmpty) return const Padding(padding: EdgeInsets.all(16), child: Notice('Aggiungi prima un kart dalla scheda Box.', title: 'Nessun kart'));
          final k = app.karts.firstWhere((x) => x.id == _id, orElse: () => app.karts.first);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), children: [
            Text(app.karts.length > 1 ? 'Assetto' : 'Assetto del kart ${k.number}', style: h1),
            const SizedBox(height: 12),
            if (app.karts.length > 1) ...[
              Choices<String>(items: {for (final x in app.karts) x.id: '${x.number}  ${x.pilotName}'}, selected: k.id, onPick: (v) => setState(() => _id = v)),
              const SizedBox(height: 12),
            ],
            Text(
              !app.sendSetup ? 'L’invio della scheda è spento nelle impostazioni.'
                  : k.setup.confirmed ? 'La scheda parte insieme all’ultimo turno scaricato.'
                  : 'Controlla i valori e conferma: finché non lo fai la scheda non viene inviata.',
              style: TextStyle(fontSize: 16, height: 1.4, color: k.setup.confirmed && app.sendSetup ? S2T.muted : S2T.warn),
            ),
            const SizedBox(height: 14),
            if (!k.setup.confirmed) ...[
              FilledButton(onPressed: () { k.setup.confirmed = true; app.save(); toast(context, 'Scheda del kart ${k.number} confermata'); }, child: const Text('Conferma questi valori')),
              const SizedBox(height: 14),
            ],
            SetupForm(key: ValueKey(k.id), setup: k.setup, onChanged: () { k.setup.confirmed = true; app.save(); }),
          ]);
        },
      );
}
