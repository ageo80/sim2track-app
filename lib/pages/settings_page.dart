import 'package:flutter/material.dart';

import '../app_state.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  void _open(BuildContext context, String path) =>
      app.native.openUrl('${app.base}$path').catchError((Object e) { if (context.mounted) toast(context, '$e'); });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), children: [
          const Text('Impostazioni', style: h1),
          const SizedBox(height: 16),
          Section(
            title: 'Cosa scaricare',
            child: Choices<SyncMode>(items: {for (final m in SyncMode.values) m: m.label}, selected: app.mode, onPick: (m) { app.mode = m; app.save(); }),
          ),
          Section(
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero, value: app.sendSetup,
              title: const Text('Invia la scheda assetto', style: TextStyle(fontSize: 17)),
              subtitle: const Text('Unita all’ultimo turno scaricato, se confermata.', style: muted),
              onChanged: (v) { app.sendSetup = v; app.save(); },
            ),
          ),
          Section(
            title: app.isTeam ? 'Scuderia ${app.ownerName}' : app.ownerName,
            subtitle: app.isTeam ? 'Piloti: ${app.pilots.map((p) => p.name).join(', ')}' : 'Codice pilota: i turni arrivano sul tuo profilo.',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (app.isTeam)
                OutlinedButton(
                  onPressed: app.busy ? null : () async {
                    try {
                      await app.refreshPilots();
                      if (context.mounted) toast(context, 'Elenco piloti aggiornato');
                    } on AppError catch (e) {
                      if (context.mounted) toast(context, e.message);
                    }
                  },
                  child: const Text('Aggiorna i piloti'),
                ),
              OutlinedButton(
                onPressed: app.busy ? null : () async {
                  if (await confirm(context, 'Cambiare codice?', 'Kart, schede e turni in attesa restano sul telefono.', 'Cambia')) await app.signOut();
                },
                child: const Text('Cambia codice'),
              ),
            ]),
          ),
          Section(
            title: 'Portale',
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: () => _open(context, '/hub/live.php'), child: const Text('Live in pista')),
              OutlinedButton(onPressed: () => _open(context, '/hub/devices.php'), child: const Text('Dispositivi')),
            ]),
          ),
          const Text('Sim2Track 1.0. App indipendente, non prodotta né approvata da AiM.', style: muted),
        ]),
      );
}
