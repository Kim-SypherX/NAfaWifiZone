import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'globe_land_data.dart';

/// Globe terrestre en points avec un reseau anime : telephones Android
/// connectes au cloud NafaVision (Ouagadougou) et liaisons Internet
/// vers les autres continents.
class NetworkGlobe extends StatefulWidget {
  const NetworkGlobe({super.key});

  @override
  State<NetworkGlobe> createState() => _NetworkGlobeState();
}

class _NetworkGlobeState extends State<NetworkGlobe>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  late final GlobePainter _painter;

  @override
  void initState() {
    super.initState();
    _painter = GlobePainter(_time);
    _ticker = createTicker((elapsed) {
      _time.value = elapsed.inMicroseconds / 1e6;
    })
      ..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect de la preference systeme "reduire les animations".
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce && _ticker.isActive) {
      _ticker.stop();
      _time.value = 6;
    } else if (!reduce && !_ticker.isActive) {
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _painter,
        size: Size.infinite,
      ),
    );
  }
}

// ============================================================
// DONNEES DU RESEAU
// ============================================================

enum _NodeKind { hub, phone, relay }

class _V {
  const _V(this.x, this.y, this.z);
  final double x, y, z;
}

class _GeoNode {
  _GeoNode(this.name, this.latDeg, this.lonDeg, this.kind) {
    final la = latDeg * math.pi / 180;
    final lo = lonDeg * math.pi / 180;
    v = _V(math.cos(la) * math.sin(lo), math.sin(la), math.cos(la) * math.cos(lo));
  }

  final String name;
  final double latDeg, lonDeg;
  final _NodeKind kind;
  late final _V v;
}

class _Link {
  _Link(this.a, this.b, {required this.backbone}) {
    final dot = (a.v.x * b.v.x + a.v.y * b.v.y + a.v.z * b.v.z).clamp(-1.0, 1.0);
    omega = math.acos(dot);
    lift = 0.05 + 0.30 * (omega / math.pi);
  }

  final _GeoNode a, b;
  final bool backbone;
  late final double omega;
  late final double lift;

  /// Point du grand cercle (avec altitude) pour u dans [0, 1].
  _V world(double u) {
    final s = math.sin(omega);
    double w1 = 1, w2 = 0;
    if (s > 1e-4) {
      w1 = math.sin((1 - u) * omega) / s;
      w2 = math.sin(u * omega) / s;
    }
    final k = 1 + lift * math.sin(math.pi * u);
    return _V(
      (a.v.x * w1 + b.v.x * w2) * k,
      (a.v.y * w1 + b.v.y * w2) * k,
      (a.v.z * w1 + b.v.z * w2) * k,
    );
  }
}

final _GeoNode _hub = _GeoNode('Ouagadougou', 12.37, -1.52, _NodeKind.hub);

final List<_GeoNode> _phones = <_GeoNode>[
  _GeoNode('Dakar', 14.70, -17.40, _NodeKind.phone),
  _GeoNode('Abidjan', 5.36, -4.00, _NodeKind.phone),
  _GeoNode('Lagos', 6.50, 3.40, _NodeKind.phone),
  _GeoNode('Casablanca', 33.60, -7.60, _NodeKind.phone),
  _GeoNode('Tunis', 36.80, 10.20, _NodeKind.phone),
  _GeoNode('Le Caire', 30.00, 31.20, _NodeKind.phone),
  _GeoNode('Addis-Abeba', 9.00, 38.70, _NodeKind.phone),
  _GeoNode('Kinshasa', -4.30, 15.30, _NodeKind.phone),
  _GeoNode('Luanda', -8.80, 13.20, _NodeKind.phone),
  _GeoNode('Nairobi', -1.30, 36.80, _NodeKind.phone),
  _GeoNode('Johannesburg', -26.20, 28.00, _NodeKind.phone),
];

final List<_GeoNode> _relays = <_GeoNode>[
  _GeoNode('Paris', 48.85, 2.35, _NodeKind.relay),
  _GeoNode('Dubai', 25.20, 55.30, _NodeKind.relay),
  _GeoNode('Singapour', 1.35, 103.80, _NodeKind.relay),
  _GeoNode('Sao Paulo', -23.50, -46.60, _NodeKind.relay),
  _GeoNode('Montreal', 45.50, -73.60, _NodeKind.relay),
];

final List<_Link> _links = <_Link>[
  for (final p in _phones) _Link(p, _hub, backbone: false),
  for (final r in _relays) _Link(_hub, r, backbone: true),
];

/// Points de terre pre-calcules (trigonometrie fixe, rotation par addition d'angles).
class _Land {
  _Land._() {
    n = kGlobeLandPoints.length ~/ 2;
    cosLat = Float64List(n);
    sinLat = Float64List(n);
    cosLon = Float64List(n);
    sinLon = Float64List(n);
    for (var i = 0; i < n; i++) {
      final la = kGlobeLandPoints[i * 2] * math.pi / 180;
      final lo = kGlobeLandPoints[i * 2 + 1] * math.pi / 180;
      cosLat[i] = math.cos(la);
      sinLat[i] = math.sin(la);
      cosLon[i] = math.cos(lo);
      sinLon[i] = math.sin(lo);
    }
  }

  static final _Land instance = _Land._();

  late final int n;
  late final Float64List cosLat, sinLat, cosLon, sinLon;
}

// ============================================================
// PEINTRE
// ============================================================

class GlobePainter extends CustomPainter {
  GlobePainter(this.time) : super(repaint: time);

  final ValueListenable<double> time;

  static const int _buckets = 5;
  static const double _tilt = 0.36;
  static final double _cosT = math.cos(_tilt);
  static final double _sinT = math.sin(_tilt);

  static const Color _cyan = Color(0xFF38BDF8);
  static const Color _emerald = Color(0xFF34D399);
  static const Color _androidGreen = Color(0xFF3DDC84);
  static const Color _navy = Color(0xFF071B38);

  late final List<Float32List> _buf =
      List<Float32List>.generate(_buckets, (_) => Float32List(_Land.instance.n * 2));
  final List<int> _cnt = List<int>.filled(_buckets, 0);
  late final List<Paint> _dotPaints = List<Paint>.generate(_buckets, (b) {
    const alphas = <double>[0.07, 0.34, 0.58, 0.84, 1.0];
    return Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFDCEEFF).withValues(alpha: alphas[b]);
  });
  static const List<double> _dotScale = <double>[0.55, 0.7, 0.85, 1.0, 1.12];

  double _cosC = 1, _sinC = 0;

  static final TextPainter _cloudIcon = TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: String.fromCharCode(Icons.cloud_done_rounded.codePoint),
      style: TextStyle(
        fontFamily: Icons.cloud_done_rounded.fontFamily,
        package: Icons.cloud_done_rounded.fontPackage,
        fontSize: 15,
        color: Colors.white,
      ),
    ),
  )..layout();

  static final TextPainter _hubLabel = TextPainter(
    textDirection: TextDirection.ltr,
    text: const TextSpan(
      text: 'NAFAVISION CLOUD',
      style: TextStyle(
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
        color: Color(0xFFBAE6FD),
      ),
    ),
  )..layout();

  _V _rot(double wx, double wy, double wz) {
    final x1 = wx * _cosC - wz * _sinC;
    final z1 = wx * _sinC + wz * _cosC;
    final y2 = wy * _cosT - z1 * _sinT;
    final z2 = wy * _sinT + z1 * _cosT;
    return _V(x1, y2, z2);
  }

  static bool _visible(_V v) => v.z >= 0 || (v.x * v.x + v.y * v.y) >= 1.0;

  Offset _screen(_V v, Offset c, double r) => Offset(c.dx + v.x * r, c.dy - v.y * r);

  void _appendCurve(
    Path path,
    Offset c,
    double r,
    int segments,
    _V Function(double u) world,
  ) {
    var pen = false;
    for (var i = 0; i <= segments; i++) {
      final w = world(i / segments);
      final v = _rot(w.x, w.y, w.z);
      if (_visible(v)) {
        final p = _screen(v, c, r);
        if (pen) {
          path.lineTo(p.dx, p.dy);
        } else {
          path.moveTo(p.dx, p.dy);
          pen = true;
        }
      } else {
        pen = false;
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final c = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 * 0.86;
    if (r <= 0) return;
    final unit = r / 240.0;

    // Balancement lent autour de l'Afrique de l'Ouest pour garder le reseau visible.
    final cl = (-1.5 + 40 * math.sin(t * 2 * math.pi / 54)) * math.pi / 180;
    _cosC = math.cos(cl);
    _sinC = math.sin(cl);

    _paintAtmosphere(canvas, c, r);
    _paintGraticule(canvas, c, r);
    _paintLand(canvas, c, r);
    _paintLinks(canvas, c, r, unit, t);
    _paintNodes(canvas, c, r, unit, t);
  }

  // ---------- Sphere ----------

  void _paintAtmosphere(Canvas canvas, Offset c, double r) {
    final glowR = r * 1.4;
    canvas.drawCircle(
      c,
      glowR,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          glowR,
          const [Color(0x0038BDF8), Color(0x0038BDF8), Color(0x4038BDF8), Color(0x0038BDF8)],
          const [0.0, 0.62, 0.714, 1.0],
        ),
    );

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c + Offset(-r * 0.3, -r * 0.35),
          r * 1.3,
          const [Color(0xFF14447F), Color(0xFF0A2449), Color(0xFF050F22)],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Lueur atmospherique interne le long du bord.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          r,
          const [Color(0x0038BDF8), Color(0x0038BDF8), Color(0x3038BDF8)],
          const [0.0, 0.8, 1.0],
        ),
    );

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x6638BDF8),
    );
  }

  void _paintGraticule(Canvas canvas, Offset c, double r) {
    final path = Path();
    for (var lat = -60; lat <= 60; lat += 30) {
      final la = lat * math.pi / 180;
      _appendCurve(path, c, r, 72, (u) {
        final lo = (u * 360 - 180) * math.pi / 180;
        return _V(math.cos(la) * math.sin(lo), math.sin(la), math.cos(la) * math.cos(lo));
      });
    }
    for (var lon = -180; lon < 180; lon += 30) {
      final lo = lon * math.pi / 180;
      _appendCurve(path, c, r, 48, (u) {
        final la = (u * 180 - 90) * math.pi / 180;
        return _V(math.cos(la) * math.sin(lo), math.sin(la), math.cos(la) * math.cos(lo));
      });
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = const Color(0x1238BDF8),
    );
  }

  // ---------- Continents en points ----------

  void _paintLand(Canvas canvas, Offset c, double r) {
    final land = _Land.instance;
    final n = land.n;
    for (var b = 0; b < _buckets; b++) {
      _cnt[b] = 0;
    }

    for (var i = 0; i < n; i++) {
      final cosLat = land.cosLat[i];
      final wx = cosLat * land.sinLon[i];
      final wz = cosLat * land.cosLon[i];
      final wy = land.sinLat[i];

      final x1 = wx * _cosC - wz * _sinC;
      final z1 = wx * _sinC + wz * _cosC;
      final y2 = wy * _cosT - z1 * _sinT;
      final z2 = wy * _sinT + z1 * _cosT;

      int b;
      if (z2 <= 0) {
        b = 0;
      } else if (z2 < 0.18) {
        b = 1;
      } else if (z2 < 0.4) {
        b = 2;
      } else if (z2 < 0.7) {
        b = 3;
      } else {
        b = 4;
      }

      final buf = _buf[b];
      final k = _cnt[b] * 2;
      buf[k] = c.dx + x1 * r;
      buf[k + 1] = c.dy - y2 * r;
      _cnt[b]++;
    }

    final base = r * 0.0105;
    for (var b = 0; b < _buckets; b++) {
      if (_cnt[b] == 0) continue;
      final paint = _dotPaints[b]..strokeWidth = base * _dotScale[b] * 2;
      canvas.drawRawPoints(
        ui.PointMode.points,
        Float32List.sublistView(_buf[b], 0, _cnt[b] * 2),
        paint,
      );
    }
  }

  // ---------- Arcs et paquets de donnees ----------

  void _paintLinks(Canvas canvas, Offset c, double r, double unit, double t) {
    final phonePath = Path();
    final backbonePath = Path();
    for (final l in _links) {
      _appendCurve(l.backbone ? backbonePath : phonePath, c, r, 40, l.world);
    }

    // Halo + trait des liaisons des telephones.
    canvas.drawPath(
      phonePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 * unit
        ..strokeCap = StrokeCap.round
        ..color = _cyan.withValues(alpha: 0.07),
    );
    canvas.drawPath(
      phonePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1 * unit.clamp(0.7, 1.4)
        ..strokeCap = StrokeCap.round
        ..color = _cyan.withValues(alpha: 0.55),
    );

    // Liaisons Internet (backbone) vers les autres continents.
    canvas.drawPath(
      backbonePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5 * unit
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF60A5FA).withValues(alpha: 0.08),
    );
    canvas.drawPath(
      backbonePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3 * unit.clamp(0.7, 1.4)
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF93C5FD).withValues(alpha: 0.7),
    );

    // Paquets : requetes vers le cloud (cyan) et tickets emis (emeraude).
    for (var j = 0; j < _links.length; j++) {
      final l = _links[j];
      for (var k = 0; k < 2; k++) {
        final speed = l.backbone ? 0.16 : 0.22;
        var u = (t * speed + j * 0.137 + k * 0.5) % 1.0;
        if (k == 1) u = 1 - u;
        final w = l.world(u);
        final v = _rot(w.x, w.y, w.z);
        if (!_visible(v)) continue;
        final p = _screen(v, c, r);
        final color = k == 0 ? _cyan : _emerald;
        canvas.drawCircle(p, 6.5 * unit, Paint()..color = color.withValues(alpha: 0.14));
        canvas.drawCircle(p, 3.6 * unit, Paint()..color = color.withValues(alpha: 0.38));
        canvas.drawCircle(p, 1.7 * unit.clamp(0.8, 1.5), Paint()..color = Colors.white);
      }
    }
  }

  // ---------- Noeuds ----------

  void _paintNodes(Canvas canvas, Offset c, double r, double unit, double t) {
    for (var i = 0; i < _relays.length; i++) {
      _paintRelay(canvas, _relays[i], c, r, unit, t, i);
    }
    for (var i = 0; i < _phones.length; i++) {
      _paintPhone(canvas, _phones[i], c, r, unit, t, i);
    }
    _paintHub(canvas, c, r, unit, t);
  }

  double _fade(_V v) => ((v.z - 0.03) / 0.22).clamp(0.0, 1.0);

  void _groundRing(
    Canvas canvas,
    Offset p,
    _V v,
    double rho,
    Color color,
    double alpha,
  ) {
    if (alpha <= 0.01) return;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(math.atan2(-v.y, v.x));
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: 2 * rho * v.z.clamp(0.15, 1.0),
        height: 2 * rho,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = color.withValues(alpha: alpha),
    );
    canvas.restore();
  }

  void _paintRelay(Canvas canvas, _GeoNode n, Offset c, double r, double unit, double t, int i) {
    final v = _rot(n.v.x, n.v.y, n.v.z);
    final a = _fade(v);
    if (a <= 0) return;
    final p = _screen(v, c, r);
    final s = (0.7 + 0.3 * v.z) * unit.clamp(0.6, 1.4);
    const color = Color(0xFF93C5FD);

    final u = (t * 0.3 + i * 0.21) % 1.0;
    _groundRing(canvas, p, v, (4 + 18 * u) * s, color, (1 - u) * 0.5 * a);
    canvas.drawCircle(p, 6 * s, Paint()..color = color.withValues(alpha: 0.18 * a));
    canvas.drawCircle(p, 3.4 * s, Paint()..color = _navy.withValues(alpha: a));
    canvas.drawCircle(
      p,
      3.4 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = color.withValues(alpha: a),
    );
    canvas.drawCircle(p, 1.3 * s, Paint()..color = Colors.white.withValues(alpha: a));
  }

  void _paintPhone(Canvas canvas, _GeoNode n, Offset c, double r, double unit, double t, int i) {
    final v = _rot(n.v.x, n.v.y, n.v.z);
    final a = _fade(v);
    if (a <= 0) return;
    final p = _screen(v, c, r);
    final s = (0.72 + 0.28 * v.z) * unit.clamp(0.6, 1.4);

    final u = (t * 0.42 + i * 0.173) % 1.0;
    _groundRing(canvas, p, v, (3 + 16 * u) * s, _androidGreen, (1 - u) * 0.55 * a);

    // Point au sol + tige.
    canvas.drawCircle(p, 2.3 * s, Paint()..color = _androidGreen.withValues(alpha: a));
    final center = p + Offset(0, -20 * s);
    canvas.drawLine(
      p,
      center + Offset(0, 11.5 * s),
      Paint()
        ..strokeWidth = 1.0
        ..color = _androidGreen.withValues(alpha: 0.6 * a),
    );

    _drawAndroidPhone(canvas, center, s, a);
  }

  void _drawAndroidPhone(Canvas canvas, Offset p, double s, double a) {
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: p, width: 13 * s, height: 23 * s),
      Radius.circular(3.6 * s),
    );
    canvas.drawCircle(p, 15 * s, Paint()..color = _androidGreen.withValues(alpha: 0.08 * a));
    canvas.drawRRect(body, Paint()..color = _navy.withValues(alpha: 0.95 * a));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = _androidGreen.withValues(alpha: a),
    );

    final green = Paint()..color = _androidGreen.withValues(alpha: a);
    // Tete du robot Android.
    canvas.drawArc(
      Rect.fromCircle(center: p + Offset(0, -2.2 * s), radius: 3.4 * s),
      math.pi,
      math.pi,
      true,
      green,
    );
    // Corps.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(p.dx - 3.4 * s, p.dy - 1.4 * s, p.dx + 3.4 * s, p.dy + 4.4 * s),
        Radius.circular(1.2 * s),
      ),
      green,
    );
    // Yeux.
    final eye = Paint()..color = _navy.withValues(alpha: a);
    canvas.drawCircle(p + Offset(-1.4 * s, -3.9 * s), 0.55 * s, eye);
    canvas.drawCircle(p + Offset(1.4 * s, -3.9 * s), 0.55 * s, eye);
    // Antennes.
    final antenna = Paint()
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round
      ..color = _androidGreen.withValues(alpha: a);
    canvas.drawLine(p + Offset(-1.9 * s, -5.3 * s), p + Offset(-3.0 * s, -7.0 * s), antenna);
    canvas.drawLine(p + Offset(1.9 * s, -5.3 * s), p + Offset(3.0 * s, -7.0 * s), antenna);
  }

  void _paintHub(Canvas canvas, Offset c, double r, double unit, double t) {
    final v = _rot(_hub.v.x, _hub.v.y, _hub.v.z);
    final a = _fade(v);
    if (a <= 0) return;
    final p = _screen(v, c, r);
    final s = (0.78 + 0.22 * v.z) * unit.clamp(0.6, 1.4);

    for (var k = 0; k < 3; k++) {
      final u = (t * 0.38 + k / 3) % 1.0;
      _groundRing(canvas, p, v, (6 + 34 * u) * s, _cyan, (1 - u) * 0.6 * a);
    }
    canvas.drawCircle(p, 9 * s, Paint()..color = _cyan.withValues(alpha: 0.22 * a));
    canvas.drawCircle(p, 4.4 * s, Paint()..color = _cyan.withValues(alpha: a));

    final badge = p + Offset(0, -34 * s);
    canvas.drawLine(
      p,
      badge + Offset(0, 12 * s),
      Paint()
        ..strokeWidth = 1.2
        ..color = _cyan.withValues(alpha: 0.7 * a),
    );
    canvas.drawCircle(badge, 19 * s, Paint()..color = _cyan.withValues(alpha: 0.16 * a));
    canvas.drawCircle(badge, 13 * s, Paint()..color = const Color(0xFF0284C7).withValues(alpha: a));
    canvas.drawCircle(
      badge,
      13 * s,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.9 * a),
    );

    // Icone cloud + etiquette, avec opacite globale.
    canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: a));
    canvas.save();
    canvas.translate(badge.dx, badge.dy);
    canvas.scale(s);
    _cloudIcon.paint(canvas, Offset(-_cloudIcon.width / 2, -_cloudIcon.height / 2));
    canvas.restore();

    final chipW = _hubLabel.width + 14 * s;
    final chipH = _hubLabel.height + 7 * s;
    final chipLeft = badge.dx + 18 * s;
    final chip = RRect.fromRectAndRadius(
      Rect.fromLTWH(chipLeft, badge.dy - chipH / 2, chipW, chipH),
      Radius.circular(chipH / 2),
    );
    canvas.drawRRect(chip, Paint()..color = _navy.withValues(alpha: 0.9));
    canvas.drawRRect(
      chip,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _cyan.withValues(alpha: 0.45),
    );
    _hubLabel.paint(canvas, Offset(chipLeft + 7 * s, badge.dy - _hubLabel.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant GlobePainter oldDelegate) => false;
}
