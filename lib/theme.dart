import 'package:flutter/material.dart';

/// Colori del portale Sim2Track.
abstract final class S2T {
  static const bg = Color(0xFF1B2834);
  static const surface = Color(0xFF243443);
  static const raised = Color(0xFF304455);
  static const line = Color(0xFF3D5265);
  static const text = Color(0xFFEFF4F8);
  static const muted = Color(0xFFA9B8C6);
  static const primary = Color(0xFF5CB8F0);
  static const mint = Color(0xFF7FD6C2);
  static const best = Color(0xFFB79CF7);
  static const warn = Color(0xFFF0B95B);
  static const bad = Color(0xFFF47C7C);
  static const ok = Color(0xFF63CF9C);
  // fasi di guida sulla mappa e linee del grafico: gli stessi colori del portale
  static const brake = Color(0xFFE5535F);
  static const apex = Color(0xFFC7991A);
  static const gas = Color(0xFF2AA7B8);
  static const lineBest = Color(0xFF9D7BEA);
  static const lineOther = Color(0xFFD98324);
}

/// Numeri: cifre tutte della stessa larghezza, così i tempi non ballano.
TextStyle numStyle(double size, {Color color = S2T.text, FontWeight weight = FontWeight.w600}) => TextStyle(
      fontFamily: 'BarlowCondensed', fontSize: size, height: 1.05, color: color, fontWeight: weight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

const muted = TextStyle(color: S2T.muted, fontSize: 15, height: 1.4);
const h1 = TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w600);
const h2 = TextStyle(fontSize: 19, height: 1.25, fontWeight: FontWeight.w600);

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: S2T.primary, onPrimary: Color(0xFF0B1A25), secondary: S2T.mint, onSecondary: Color(0xFF0B1A25),
    surface: S2T.surface, onSurface: S2T.text, error: S2T.bad, onError: Color(0xFF2A0D0D), outline: S2T.line,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: S2T.bg,
    fontFamily: 'Barlow',
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 52), shape: shape, textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 17, fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: shape, foregroundColor: S2T.text, side: const BorderSide(color: S2T.line), textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w500))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: const TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w500))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: S2T.raised, contentTextStyle: TextStyle(fontFamily: 'Barlow', color: S2T.text, fontSize: 16)),
  );
}

/// 48.725 oppure 1:02.314
String lapTime(int ms) {
  if (ms <= 0) return '--.---';
  final s = (ms % 60000) / 1000;
  return ms >= 60000 ? '${ms ~/ 60000}:${s.toStringAsFixed(3).padLeft(6, '0')}' : s.toStringAsFixed(3);
}

/// Numero con la virgola.
String it(num v, [int dec = 1]) => v.toStringAsFixed(dec).replaceAll('.', ',');

String signed(num v, [int dec = 3]) => '${v > 0 ? '+' : '−'}${it(v.abs(), dec)}';

/// "2026-11-07 15:13:56" diventa "07/11/2026, 15:13".
String dateTimeIt(String sql) {
  if (sql.length < 16) return 'data non disponibile';
  return '${sql.substring(8, 10)}/${sql.substring(5, 7)}/${sql.substring(0, 4)}, ${sql.substring(11, 16)}';
}

String kb(int bytes) => bytes >= 1048576 ? '${it(bytes / 1048576)} MB' : '${(bytes / 1024).round()} KB';
