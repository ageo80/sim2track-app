import 'package:flutter/material.dart';

import '../app_state.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets/common.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _code = TextEditingController();
  bool _wait = false;
  String _error = '';

  @override
  void dispose() { _code.dispose(); super.dispose(); }

  Future<void> _go() async {
    if (_code.text.replaceAll(RegExp('[^A-Za-z0-9]'), '').length != 19) {
      setState(() => _error = 'Il codice inizia con S2T e ha 19 caratteri, trattini esclusi.');
      return;
    }
    setState(() { _wait = true; _error = ''; });
    try {
      await app.signIn(_code.text);
    } on AppError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _wait = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 56, 24, 24), children: [
            Text('Sim2Track', style: numStyle(56)),
            const SizedBox(height: 12),
            const Text('Dal MyChron al telefono, dal telefono al portale.', style: TextStyle(fontSize: 20, height: 1.35)),
            const SizedBox(height: 40),
            const Text('Inserisci il codice dispositivo', style: h2),
            const SizedBox(height: 6),
            const Text('Lo crei sul portale, menu Dispositivi. Il codice pilota vale per te, il codice team per tutta la scuderia.', style: muted),
            const SizedBox(height: 18),
            TextField(
              controller: _code, autocorrect: false, enableSuggestions: false, textCapitalization: TextCapitalization.characters,
              style: numStyle(24),
              decoration: InputDecoration(labelText: 'Codice', hintText: 'S2T-XXXX-XXXX-XXXX-XXXX', border: const OutlineInputBorder(), errorText: _error.isEmpty ? null : _error, errorMaxLines: 4),
              onSubmitted: (_) => _go(),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: _wait ? null : _go, child: Text(_wait ? 'Controllo il codice...' : 'Collega il telefono')),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => app.native.openUrl('${app.base}/hub/devices.php').catchError((Object e) { if (context.mounted) toast(context, '$e'); }),
              child: const Text('Apri il portale per creare un codice'),
            ),
          ]),
        ),
      );
}
