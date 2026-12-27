import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Apre una pagina del portale sopra l'app, con l'accesso già fatto nel browser del telefono.
void openPortal(BuildContext context, String path) =>
    app.native.openUrl('${app.base}$path').catchError((Object e) { if (context.mounted) toast(context, '$e'); });

/// Tutto il portale a portata di mano.
class PortalPage extends StatelessWidget {
  const PortalPage({super.key});

  static const _groups = <(String, List<(IconData, String, String, String)>)>[
    ('In pista', [
      (Icons.sensors, 'Live in pista', 'Giri e posizione dal tracker sul kart', '/hub/live.php'),
      (Icons.show_chart, 'Telemetrie e giri', 'Archivio completo dei turni', '/hub/telemetry.php'),
      (Icons.alt_route, 'Curva per curva', 'L’ultima sessione, a schermo grande', '/hub/academy_giro.php'),
      (Icons.garage_outlined, 'Kart e mezzi', 'Il garage', '/hub/fleet.php'),
    ]),
    ('Piloti e gare', [
      (Icons.badge_outlined, 'Passaporto pilota', 'Punteggio e risultati', '/hub/dashboard.php'),
      (Icons.groups_outlined, 'Scuderie', 'Piloti e ruoli', '/hub/teams.php'),
      (Icons.confirmation_number_outlined, 'Gare e prenotazioni', '', '/hub/my-bookings.php'),
      (Icons.sports_esports_outlined, 'Gare iRacing', '', '/hub/iracing_races.php'),
      (Icons.videogame_asset_outlined, 'Gare Steam', '', '/hub/steam_races.php'),
    ]),
    ('Account', [
      (Icons.person_outline, 'Profilo', '', '/hub/profile.php'),
      (Icons.key_outlined, 'Dispositivi', 'Codici per app, Bridge e tracker', '/hub/devices.php'),
    ]),
  ];

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 24), children: [
        const Text('Portale', style: h1),
        const SizedBox(height: 6),
        const Text('La prima volta entra con email e password del portale: il codice dell’app serve solo a caricare i turni.', style: muted),
        const SizedBox(height: 18),
        for (final (title, items) in _groups) ...[
          Text(title, style: h2),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Material(
              color: S2T.surface,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final (icon, name, note, path) in items)
                  ListTile(
                    minTileHeight: 60,
                    leading: Icon(icon, color: S2T.primary),
                    title: Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                    subtitle: note.isEmpty ? null : Text(note, style: const TextStyle(fontSize: 14, color: S2T.muted)),
                    trailing: const Icon(Icons.open_in_new, size: 18, color: S2T.muted),
                    onTap: () => openPortal(context, path),
                  ),
              ]),
            ),
          ),
        ],
      ]);
}
