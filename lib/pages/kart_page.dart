import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Numero, pilota e MyChron di un kart.
class KartPage extends StatefulWidget {
  const KartPage({super.key, required this.kart});
  final Kart kart;
  @override
  State<KartPage> createState() => _KartPageState();
}

class _KartPageState extends State<KartPage> {
  Kart get k => widget.kart;
  late final _ssid = TextEditingController(text: k.ssid);
  bool _scan = false;
  String _error = '';

  @override
  void dispose() { _ssid.dispose(); super.dispose(); }

  void _setNet(String ssid, String bssid) {
    k.ssid = ssid; k.bssid = bssid;
    app.save();
  }

  Future<void> _search() async {
    setState(() { _scan = true; _error = ''; });
    try {
      final nets = await app.native.scan();
      if (!mounted) return;
      setState(() => _scan = false);
      final n = await showModalBottomSheet<WifiNet>(
        context: context, backgroundColor: S2T.surface, isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 16), children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(nets.any((n) => n.isAim) ? 'Scegli il MyChron del kart ${k.number}' : 'Nessun MyChron trovato. Accendilo, attiva il suo Wi-Fi e cerca di nuovo.', style: h2),
              ),
              const SizedBox(height: 8),
              for (final n in nets)
                ListTile(leading: Icon(n.isAim ? Icons.speed : Icons.wifi, color: n.isAim ? S2T.mint : S2T.muted), title: Text(n.ssid), subtitle: Text(n.level > -60 ? 'Segnale forte' : n.level > -75 ? 'Segnale medio' : 'Segnale debole', style: muted), onTap: () => Navigator.pop(c, n)),
            ]),
          ),
        ),
      );
      if (n != null && mounted) { setState(() => _ssid.text = n.ssid); _setNet(n.ssid, n.bssid); }
    } on AppError catch (e) {
      if (mounted) setState(() { _scan = false; _error = e.message; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: S2T.bg, title: Text('Kart ${k.number}')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Section(
            title: 'Numero e pilota',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              NumberStepper(label: 'Numero del kart', value: '${k.number}', onStep: (d) { setState(() => k.number = (k.number + d).clamp(1, 999).toInt()); app.save(); }),
              const SizedBox(height: 16),
              Choices<int>(items: {for (final p in app.pilots) p.id: p.name}, selected: k.pilotId, onPick: (id) {
                setState(() { if (k.pilotId != id) k.assetId = -1; k.pilotId = id; k.pilotName = app.pilots.firstWhere((p) => p.id == id).name; });
                app.save();
              }),
            ]),
          ),
          Section(
            title: 'MyChron',
            subtitle: 'Ogni MyChron ha un suo Wi-Fi, il nome inizia con AiM.',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: _ssid, autocorrect: false, enableSuggestions: false,
                decoration: InputDecoration(labelText: 'Nome del Wi-Fi', hintText: 'AiM-MYC5-...', border: const OutlineInputBorder(), errorText: _error.isEmpty ? null : _error, errorMaxLines: 4),
                onChanged: (v) => _setNet(v.trim(), ''),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _scan ? null : _search, icon: const Icon(Icons.wifi_find), label: Text(_scan ? 'Cerco le reti vicine...' : 'Cerca il MyChron')),
            ]),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: S2T.bad),
            onPressed: () async {
              if (!await confirm(context, 'Eliminare il kart ${k.number}?', 'Si perdono associazione e scheda assetto sul telefono. I turni sul portale restano.', 'Elimina')) return;
              app.karts.remove(k);
              await app.save();
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Elimina kart'),
          ),
        ]),
      );
}
