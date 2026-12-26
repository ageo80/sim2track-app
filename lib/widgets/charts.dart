import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

void _label(Canvas c, String s, Offset at, {Color color = S2T.muted, double size = 13, FontWeight weight = FontWeight.w500, bool center = false}) {
  final t = TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: 'Barlow', fontSize: size, color: color, fontWeight: weight)), textDirection: TextDirection.ltr)..layout();
  t.paint(c, center ? at - Offset(t.width / 2, t.height / 2) : at);
  t.dispose();
}

/// Tracciato colorato per fase di guida, con le curve numerate. Toccando una curva la si seleziona.
class TrackMap extends StatelessWidget {
  const TrackMap({super.key, required this.trace, required this.corners, required this.cursor, required this.selected, required this.onCorner});
  final Trace trace;
  final List<Corner> corners;
  final ValueNotifier<int?> cursor;
  final int? selected;
  final void Function(int n) onCorner;

  /// Coordinate in metri portate dentro [size], nord in alto.
  static List<Offset> project(Trace t, Size size, double pad) {
    final k = math.cos(t.lat.first * math.pi / 180);
    final p = [for (var i = 0; i < t.length; i++) Offset((t.lon[i] - t.lon.first) * 111320 * k, -(t.lat[i] - t.lat.first) * 110540)];
    var l = p.first.dx, r = l, a = p.first.dy, b = a;
    for (final o in p) { l = math.min(l, o.dx); r = math.max(r, o.dx); a = math.min(a, o.dy); b = math.max(b, o.dy); }
    final s = math.min((size.width - 2 * pad) / math.max(1.0, r - l), (size.height - 2 * pad) / math.max(1.0, b - a));
    final dx = (size.width - (r - l) * s) / 2, dy = (size.height - (b - a) * s) / 2;
    return [for (final o in p) Offset((o.dx - l) * s + dx, (o.dy - a) * s + dy)];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = Size(box.maxWidth, 320), pts = project(trace, size, 26);
        return Semantics(
          label: 'Mappa del giro migliore con frenata, percorrenza e gas',
          child: GestureDetector(
            onTapUp: (d) {
              var best = 44.0; int? n;
              for (final c in corners) {
                if (c.apex >= pts.length) continue;
                final q = (pts[c.apex] - d.localPosition).distance;
                if (q < best) { best = q; n = c.n; }
              }
              if (n != null) onCorner(n);
            },
            child: CustomPaint(size: size, painter: _MapPainter(trace, corners, pts, cursor, selected)),
          ),
        );
      });
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.trace, this.corners, this.pts, this.cursor, this.selected) : super(repaint: cursor);
  final Trace trace;
  final List<Corner> corners;
  final List<Offset> pts;
  final ValueNotifier<int?> cursor;
  final int? selected;

  Path _path(int a, int b) {
    final p = Path()..moveTo(pts[a].dx, pts[a].dy);
    for (var i = a + 1; i <= b; i++) { p.lineTo(pts[i].dx, pts[i].dy); }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final n = pts.length;
    Paint pen(Color c, double w) => Paint()..color = c..strokeWidth = w..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round;
    canvas.drawPath(_path(0, n - 1), pen(const Color(0xFF111A22), 11));
    for (final c in corners) {
      if (c.n == selected && c.z1 < n && c.z0 < c.z1) canvas.drawPath(_path(c.z0, c.z1), pen(S2T.text, 11));
    }
    for (var a = 0; a < n - 1;) {
      var b = a + 1;
      while (b < n - 1 && trace.phase[b] == trace.phase[a]) { b++; }
      final f = trace.phase[a];
      canvas.drawPath(_path(a, b), pen(f == 'b' ? S2T.brake : f == 'g' ? S2T.gas : S2T.apex, f == 'b' ? 6 : 4.5)..strokeCap = StrokeCap.butt);
      a = b;
    }
    // traguardo
    final d = pts[math.min(3, n - 1)] - pts.first, g = d.direction + math.pi / 2, o = Offset(math.cos(g), math.sin(g)) * 9;
    canvas.drawLine(pts.first - o, pts.first + o, pen(S2T.text, 3));
    for (final c in corners) {
      if (c.apex >= n) continue;
      final p = pts[c.apex], on = c.n == selected;
      canvas.drawCircle(p, 12, Paint()..color = on ? S2T.primary : const Color(0xFF111A22));
      canvas.drawCircle(p, 12, pen(on ? S2T.primary : S2T.muted, 1.5));
      _label(canvas, '${c.n}', p, color: on ? const Color(0xFF0B1A25) : S2T.text, size: 14, weight: FontWeight.w600, center: true);
    }
    final k = cursor.value;
    if (k != null && k < n) {
      canvas.drawCircle(pts[k], 8, Paint()..color = S2T.lineBest);
      canvas.drawCircle(pts[k], 8, pen(S2T.text, 2.5));
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => o.selected != selected || o.trace != trace || o.pts.length != pts.length || o.pts.last != pts.last;
}

/// Velocità lungo il giro. Trascinando il dito si leggono i valori nel punto.
class SpeedChart extends StatelessWidget {
  const SpeedChart({super.key, required this.best, required this.other, required this.step, required this.corners, required this.cursor, required this.selected});
  final LapLine best;
  final LapLine? other;
  final double step;
  final List<Corner> corners;
  final ValueNotifier<int?> cursor;
  final int? selected;

  static const _left = 34.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        void at(double x) {
          final w = box.maxWidth - _left;
          if (w > 0) cursor.value = (((x - _left) / w).clamp(0.0, 1.0) * (best.v.length - 1)).round();
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ValueListenableBuilder<int?>(valueListenable: cursor, builder: (_, i, __) => _readout(i)),
          const SizedBox(height: 8),
          Semantics(
            label: 'Velocità in funzione della distanza',
            child: GestureDetector(
              onTapDown: (d) => at(d.localPosition.dx),
              onHorizontalDragStart: (d) => at(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
              child: CustomPaint(size: Size(box.maxWidth, 230), painter: _SpeedPainter(best, other, step, corners, cursor, selected)),
            ),
          ),
        ]);
      });

  Widget _key(Color c, String label, String value) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 18, height: 4, color: c),
        const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15))),
        const SizedBox(width: 8),
        Text(value, style: numStyle(20)),
      ]);

  Widget _readout(int? i) {
    final o = other;
    String v(LapLine l) => i != null && i < l.v.length ? '${l.v[i].round()} km/h' : '';
    final both = o != null && i != null && i < best.t.length && i < o.t.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _key(S2T.lineBest, '${best.label}, il migliore', v(best)),
      if (o != null) Padding(padding: const EdgeInsets.only(top: 4), child: _key(S2T.lineOther, o.label, v(o))),
      const SizedBox(height: 4),
      Text(i == null ? 'Trascina sul grafico per leggere i valori.' : 'A ${(i * step).round()} m${both ? ', distacco ${signed(best.t[i] - o.t[i], 2)} s' : ''}', style: muted),
    ]);
  }
}

class _SpeedPainter extends CustomPainter {
  _SpeedPainter(this.best, this.other, this.step, this.corners, this.cursor, this.selected) : super(repaint: cursor);
  final LapLine best;
  final LapLine? other;
  final double step;
  final List<Corner> corners;
  final ValueNotifier<int?> cursor;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    const left = SpeedChart._left, bottom = 22.0;
    if (best.v.length < 2) return;
    final all = [...best.v, ...?other?.v], n = best.v.length;
    final lo = (all.reduce(math.min) / 20).floor() * 20.0, hi = math.max(lo + 20, (all.reduce(math.max) / 20).ceil() * 20.0);
    final w = size.width - left, h = size.height - bottom;
    double x(num i) => left + i / (n - 1) * w;
    double y(double v) => h - (v - lo) / (hi - lo) * (h - 8);
    final grid = Paint()..color = S2T.line..strokeWidth = 1;
    for (var v = lo; v <= hi; v += (hi - lo) > 100 ? 40 : 20) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      _label(canvas, '${v.round()}', Offset(0, y(v) - 9));
    }
    for (final c in corners) {
      if (c.n == selected && c.z1 < n) canvas.drawRect(Rect.fromLTRB(x(c.z0), 0, x(c.z1), h), Paint()..color = const Color(0x335CB8F0));
      if (c.apex < n) _label(canvas, '${c.n}', Offset(x(c.apex), h + 12), center: true, color: c.n == selected ? S2T.primary : S2T.muted);
    }
    void line(LapLine l, Color c, double width) {
      final m = math.min(n, l.v.length), p = Path()..moveTo(x(0), y(l.v[0]));
      for (var i = 1; i < m; i++) { p.lineTo(x(i), y(l.v[i])); }
      canvas.drawPath(p, Paint()..color = c..strokeWidth = width..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round);
    }
    final o = other;
    if (o != null && o.v.length > 1) line(o, S2T.lineOther, 2);
    line(best, S2T.lineBest, 2.5);
    final k = cursor.value;
    if (k != null && k < n) {
      canvas.drawLine(Offset(x(k), 0), Offset(x(k), h), Paint()..color = S2T.text..strokeWidth = 1);
      canvas.drawCircle(Offset(x(k), y(best.v[k])), 5, Paint()..color = S2T.lineBest);
      if (o != null && k < o.v.length) canvas.drawCircle(Offset(x(k), y(o.v[k])), 5, Paint()..color = S2T.lineOther);
    }
  }

  @override
  bool shouldRepaint(_SpeedPainter o) => o.best != best || o.other != other || o.selected != selected;
}
