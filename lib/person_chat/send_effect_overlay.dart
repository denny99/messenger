// Messenger (Effekte): die Fläche über dem Chat, die einen [SendEffect]
// abspielt, und das Zeichnen der Teilchen. Ein [AnimationController] je
// Fläche, ein [CustomPainter], der aus Zeit und Zufallszahl alles neu
// rechnet (kein Zustand je Teilchen). Nimmt nie Tipps an, steht nicht im
// Vorlese-Baum und zeigt bei „Bewegung reduzieren“ nichts.
//
// Die Farben der Teilchen sind eine feste Palette je Effekt (wie die
// Saison-Szenen): Konfetti, Feuerwerk und Ostereier sind bunt, egal welches
// Farbschema die App hat.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';

/// Spielt, was [controller] verlangt, über die ganze Fläche.
class SendEffectOverlay extends StatefulWidget {
  final SendEffectController controller;

  const SendEffectOverlay({required this.controller, super.key});

  @override
  State<SendEffectOverlay> createState() => _SendEffectOverlayState();
}

class _SendEffectOverlayState extends State<SendEffectOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController(vsync: this);
  SendEffectRun? _run;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onPlay);
  }

  @override
  void didUpdateWidget(SendEffectOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onPlay);
      widget.controller.addListener(_onPlay);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onPlay);
    _progress.dispose();
    super.dispose();
  }

  void _onPlay() {
    final run = widget.controller.current;
    if (run == null || !mounted) return;
    if (Motion.reduced(context)) {
      widget.controller.finished(run);
      return;
    }
    // Derselbe Effekt läuft gerade erst an (etwa Sticker-Vorschlag und das
    // Echo des Stickers): nicht von vorn beginnen.
    final running = _run;
    if (running != null &&
        running.effect == run.effect &&
        _progress.isAnimating &&
        _progress.value < 0.4) {
      widget.controller.finished(run);
      return;
    }
    setState(() => _run = run);
    _progress.duration = run.effect.duration;
    _progress.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _run != run) return;
      widget.controller.finished(run);
      setState(() => _run = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    if (run == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: SendEffectPainter(
              run: run,
              progress: _progress,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
        ),
      ),
    );
  }
}

class SendEffectPainter extends CustomPainter {
  final SendEffectRun run;
  final Animation<double> progress;
  final bool dark;

  SendEffectPainter({
    required this.run,
    required this.progress,
    required this.dark,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) => paintSendEffect(
    canvas,
    size,
    run.effect,
    progress.value,
    seed: run.serial,
    dark: dark,
  );

  @override
  bool shouldRepaint(SendEffectPainter old) =>
      old.run != run || old.dark != dark || old.progress != progress;
}

/// Zeichnet [effect] zum Zeitpunkt [t] (0 bis 1) auf [canvas]. Gleiche
/// [seed] gibt gleiche Teilchen; [dark] wählt die Farben fürs dunkle
/// Schema. Auch für Vorschaubilder.
void paintSendEffect(
  Canvas canvas,
  Size size,
  SendEffect effect,
  double t, {
  int seed = 1,
  bool dark = false,
}) {
  if (size.isEmpty || t <= 0 || t >= 1) return;
  final fx = _Fx(
    canvas: canvas,
    size: size,
    s: t * effect.duration.inMilliseconds / 1000,
    t: t,
    seed: seed,
    dark: dark,
  );
  // Zum Ende blendet alles gemeinsam aus.
  final fade = t < 0.8 ? 1.0 : (1 - t) / 0.2;
  if (fade < 1) {
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Colors.black.withValues(alpha: fade),
    );
  }
  switch (effect) {
    case SendEffect.birthday:
      fx.balloons();
      fx.confettiBurst();
    case SendEffect.newYear:
      fx.fireworks();
    case SendEffect.christmas:
      fx.snow();
    case SendEffect.easter:
      fx.eggs();
    case SendEffect.love:
      fx.hearts();
    case SendEffect.congrats:
      fx.confettiRain();
    case SendEffect.thanks:
      fx.sparkles();
    case SendEffect.goodLuck:
      fx.clovers();
    case SendEffect.getWell:
      fx.getWell();
    case SendEffect.cheers:
      fx.bubbles();
    case SendEffect.halloween:
      fx.bats();
    case SendEffect.lasers:
      fx.lasers();
  }
  if (fade < 1) canvas.restore();
}

// ---------------------------------------------------------------------------
// Paletten (fest, wie die Saison-Szenen).

const _festive = [
  Color(0xFFFF5A5F), // theme-ok: Teilchen des Effekts
  Color(0xFFFFB400), // theme-ok: Teilchen des Effekts
  Color(0xFFFFE14D), // theme-ok: Teilchen des Effekts
  Color(0xFF3DDC97), // theme-ok: Teilchen des Effekts
  Color(0xFF4C9AFF), // theme-ok: Teilchen des Effekts
  Color(0xFF9B5DE5), // theme-ok: Teilchen des Effekts
  Color(0xFFFF6FB5), // theme-ok: Teilchen des Effekts
];

const _fireworks = [
  Color(0xFFFFD166), // theme-ok: Teilchen des Effekts
  Color(0xFFFF5D73), // theme-ok: Teilchen des Effekts
  Color(0xFF5CE1E6), // theme-ok: Teilchen des Effekts
  Color(0xFFF15BB5), // theme-ok: Teilchen des Effekts
  Color(0xFF8AFF80), // theme-ok: Teilchen des Effekts
  Color(0xFFFFF4E0), // theme-ok: Teilchen des Effekts
];

const _pastel = [
  Color(0xFFF9A8D4), // theme-ok: Teilchen des Effekts
  Color(0xFF8EC5FF), // theme-ok: Teilchen des Effekts
  Color(0xFF8CE0A4), // theme-ok: Teilchen des Effekts
  Color(0xFFFFE066), // theme-ok: Teilchen des Effekts
  Color(0xFFC3A6FF), // theme-ok: Teilchen des Effekts
  Color(0xFFFFB38A), // theme-ok: Teilchen des Effekts
];

const _reds = [
  Color(0xFFFF4D6D), // theme-ok: Teilchen des Effekts
  Color(0xFFFF758F), // theme-ok: Teilchen des Effekts
  Color(0xFFE5383B), // theme-ok: Teilchen des Effekts
  Color(0xFFFF5C8A), // theme-ok: Teilchen des Effekts
  Color(0xFFC9184A), // theme-ok: Teilchen des Effekts
];

const _greens = [
  Color(0xFF2DC653), // theme-ok: Teilchen des Effekts
  Color(0xFF25A244), // theme-ok: Teilchen des Effekts
  Color(0xFF6BCB77), // theme-ok: Teilchen des Effekts
  Color(0xFF1E8E3E), // theme-ok: Teilchen des Effekts
];

const _lasers = [
  Color(0xFF00F5D4), // theme-ok: Teilchen des Effekts
  Color(0xFFF15BB5), // theme-ok: Teilchen des Effekts
  Color(0xFFFEE440), // theme-ok: Teilchen des Effekts
  Color(0xFF9B5DE5), // theme-ok: Teilchen des Effekts
  Color(0xFF00BBF9), // theme-ok: Teilchen des Effekts
];

const _gold = Color(0xFFFFC93C); // theme-ok: Teilchen des Effekts
const _deepGold = Color(0xFFE0A100); // theme-ok: Teilchen des Effekts
const _paleGold = Color(0xFFFFF1B8); // theme-ok: Teilchen des Effekts
const _snowLight = Color(0xFF86B6DD); // theme-ok: Teilchen des Effekts
const _snowDark = Color(0xFFF4F8FF); // theme-ok: Teilchen des Effekts
const _plaster = Color(0xFFF0BE86); // theme-ok: Teilchen des Effekts
const _champagne = Color(0xFFE2B33C); // theme-ok: Teilchen des Effekts
const _champagneDark = Color(0xFFF6D98A); // theme-ok: Teilchen des Effekts
const _batLight = Color(0xFF2B2536); // theme-ok: Teilchen des Effekts
const _batDark = Color(0xFF9D8CCF); // theme-ok: Teilchen des Effekts
const _pumpkin = Color(0xFFFF8C42); // theme-ok: Teilchen des Effekts
const _night = Color(0xFF0A0F2C); // theme-ok: Himmel des Feuerwerks
const _dusk = Color(0xFF2B1850); // theme-ok: Himmel des Feuerwerks

/// [color] heller (`amount` > 0) oder dunkler.
Color _shade(Color color, double amount) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

Color _alpha(Color color, double alpha) =>
    color.withValues(alpha: (color.a * alpha).clamp(0.0, 1.0));

// ---------------------------------------------------------------------------
// Formen in einer Einheitsgröße (etwa -1 bis 1).

/// Herz nach x = 16 sin³t, y = 13 cos t − 5 cos 2t − 2 cos 3t − cos 4t.
final Path _heart = () {
  final path = Path();
  const steps = 48;
  for (var i = 0; i <= steps; i++) {
    final a = 2 * pi * i / steps;
    final x = 16 * pow(sin(a), 3) / 17;
    final y =
        -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a)) / 17;
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  return path..close();
}();

/// Vierzackiger Funkelstern ✦.
final Path _sparkle = Path()
  ..moveTo(0, -1)
  ..quadraticBezierTo(0.08, -0.08, 1, 0)
  ..quadraticBezierTo(0.08, 0.08, 0, 1)
  ..quadraticBezierTo(-0.08, 0.08, -1, 0)
  ..quadraticBezierTo(-0.08, -0.08, 0, -1)
  ..close();

/// Fünfzackiger Stern.
final Path _star = () {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final r = i.isEven ? 1.0 : 0.45;
    final a = -pi / 2 + i * pi / 5;
    final p = Offset(cos(a) * r, sin(a) * r);
    if (i == 0) {
      path.moveTo(p.dx, p.dy);
    } else {
      path.lineTo(p.dx, p.dy);
    }
  }
  return path..close();
}();

/// Ei, oben schmaler als unten.
final Path _egg = Path()
  ..moveTo(0, -1.3)
  ..cubicTo(0.55, -1.3, 1, -0.65, 1, 0)
  ..cubicTo(1, 0.55, 0.55, 1, 0, 1)
  ..cubicTo(-0.55, 1, -1, 0.55, -1, 0)
  ..cubicTo(-1, -0.65, -0.55, -1.3, 0, -1.3)
  ..close();

// ---------------------------------------------------------------------------

class _Fx {
  final Canvas canvas;
  final Size size;

  /// Sekunden seit dem Start.
  final double s;

  /// Fortschritt 0 bis 1.
  final double t;
  final int seed;
  final bool dark;

  _Fx({
    required this.canvas,
    required this.size,
    required this.s,
    required this.t,
    required this.seed,
    required this.dark,
  });

  double get w => size.width;
  double get h => size.height;

  /// Größe der Teilchen: auf großen Flächen etwas größer.
  double get unit => (size.shortestSide / 420).clamp(0.85, 1.5);

  Random rng(int salt) => Random(seed * 7919 + salt);

  static double r(Random rnd, double a, double b) =>
      a + rnd.nextDouble() * (b - a);

  static T pick<T>(Random rnd, List<T> list) => list[rnd.nextInt(list.length)];

  /// Weg mit Luftwiderstand [k] und Schwerkraft [g] ab Geschwindigkeit
  /// [v0] nach [time] Sekunden.
  static double drag(double v0, double g, double k, double time) =>
      (g / k) * time + (v0 - g / k) * (1 - exp(-k * time)) / k;

  void shape(
    Path unitPath,
    Offset at,
    double scale,
    Paint paint, {
    double rotation = 0,
    double scaleY = 1,
  }) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(rotation)
      ..scale(scale, scale * scaleY);
    canvas.drawPath(unitPath, paint);
    canvas.restore();
  }

  /// Ein Stück Konfetti: Streifen, der sich dreht und kippt, oder Punkt.
  void confettiPiece(
    Random rnd,
    Offset at,
    Color color,
    double time, {
    double alpha = 1,
  }) {
    final round = rnd.nextDouble() < 0.25;
    final rotation = r(rnd, 0, 2 * pi) + r(rnd, -6, 6) * time;
    final flip = cos(r(rnd, 0, 2 * pi) + r(rnd, 5, 11) * time);
    final paint = Paint()
      ..color = _alpha(flip < 0 ? _shade(color, -0.12) : color, alpha);
    if (round) {
      canvas.drawCircle(at, r(rnd, 3, 4.4) * unit, paint);
      return;
    }
    final pw = r(rnd, 8, 13) * unit;
    final ph = r(rnd, 4, 6.5) * unit;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(rotation)
      ..scale(1, flip.abs().clamp(0.15, 1.0));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: pw, height: ph),
        Radius.circular(ph / 3),
      ),
      paint,
    );
    canvas.restore();
  }

  // ---- Geburtstag: Konfetti aus zwei Knallbonbons unten, Ballons -------

  void confettiBurst() {
    final rnd = rng(1);
    const k = 2.2;
    for (var i = 0; i < 150; i++) {
      final fromLeft = i.isEven;
      final start = (fromLeft ? 0.0 : 0.14) + r(rnd, 0, 0.12);
      final time = s - start;
      final color = pick(rnd, _festive);
      final vx = r(rnd, 0.25, 1.9); // Breiten je Sekunde
      final vy = -r(rnd, 1.2, 2.8) * h; // nach oben
      final wobble = r(rnd, 0, 2 * pi);
      final pieceRnd = Random(rnd.nextInt(1 << 30));
      if (time <= 0) continue;
      final dx = vx * w * (1 - exp(-k * time)) / k;
      final x = fromLeft ? dx : w - dx;
      final y = h + 10 + drag(vy, 1.1 * h, k, time);
      final flutter = sin(time * 6 + wobble) * 10 * unit * min(time, 1);
      confettiPiece(pieceRnd, Offset(x + flutter, y), color, time);
    }
  }

  void balloons() {
    final rnd = rng(2);
    final count = (w / 70).clamp(6, 12).round();
    for (var i = 0; i < count; i++) {
      final color = _festive[(i * 3 + seed) % _festive.length];
      final x0 = (i + r(rnd, 0.2, 0.8)) / count * w;
      final radius = r(rnd, 22, 32) * unit;
      final delay = r(rnd, 0, 0.6);
      final speed = r(rnd, 0.42, 0.62) * h;
      final sway = r(rnd, 0, 2 * pi);
      final time = s - delay;
      if (time <= 0) continue;
      // Erst langsam, dann gleichmäßig nach oben.
      final rise = speed * (time - 0.35 * (1 - exp(-time / 0.35)));
      final y = h + radius * 1.4 - rise;
      final x = x0 + sin(time * 1.6 + sway) * 14 * unit;
      _balloon(Offset(x, y), radius, color, sin(time * 1.6 + sway) * 0.12);
    }
  }

  void _balloon(Offset c, double radius, Color color, double tilt) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(tilt);
    final ry = radius * 1.18;
    // Schnur
    final string = Path()
      ..moveTo(0, ry + 4)
      ..quadraticBezierTo(
        -radius * 0.35,
        ry + radius * 0.9,
        0,
        ry + radius * 1.6,
      )
      ..quadraticBezierTo(
        radius * 0.3,
        ry + radius * 2.2,
        -radius * 0.1,
        ry + radius * 2.8,
      );
    canvas.drawPath(
      string,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _alpha(_shade(color, -0.25), 0.8),
    );
    // Knoten
    canvas.drawPath(
      Path()
        ..moveTo(0, ry - 2)
        ..lineTo(-4, ry + 5)
        ..lineTo(4, ry + 5)
        ..close(),
      Paint()..color = _shade(color, -0.1),
    );
    final body = Rect.fromCenter(
      center: Offset.zero,
      width: radius * 2,
      height: ry * 2,
    );
    canvas.drawOval(
      body,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-radius * 0.35, -ry * 0.4),
          radius * 1.9,
          [_shade(color, 0.18), color, _shade(color, -0.15)],
          [0, 0.45, 1],
        ),
    );
    // Glanzlicht
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-radius * 0.42, -ry * 0.45),
        width: radius * 0.38,
        height: ry * 0.5,
      ),
      Paint()..color = _alpha(_shade(color, 0.35), 0.7),
    );
    canvas.restore();
  }

  // ---- Glückwunsch: Konfetti regnet von oben --------------------------

  void confettiRain() {
    final rnd = rng(3);
    final count = (w / 3).clamp(110, 240).round();
    for (var i = 0; i < count; i++) {
      final color = pick(rnd, _festive);
      final x0 = r(rnd, 0, w);
      final y0 = -20 - r(rnd, 0, 0.7) * h;
      final speed = r(rnd, 0.38, 0.62) * h;
      final wobble = r(rnd, 0, 2 * pi);
      final pieceRnd = Random(rnd.nextInt(1 << 30));
      // Zu Beginn schneller: es „schneit“ sofort herein.
      final y = y0 + speed * s + 0.45 * h * (1 - exp(-s * 2.5));
      if (y < -20 || y > h + 20) continue;
      final x = x0 + sin(s * 3 + wobble) * 16 * unit;
      confettiPiece(pieceRnd, Offset(x, y), color, s);
    }
  }

  /// Nachthimmel über der Fläche, [strength] 0 bis 1.
  void nightSky(double strength) {
    final a = strength.clamp(0.0, 1.0);
    if (a <= 0) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          _alpha(_night, 0.88 * a),
          _alpha(_dusk, 0.7 * a),
        ]),
    );
  }

  // ---- Neujahr: Feuerwerk über abgedunkelter Fläche -------------------

  void fireworks() {
    nightSky(min(t / 0.1, 1.0) * min((1 - t) / 0.2, 1.0));
    final rnd = rng(4);
    final rockets = (w / 110).clamp(5, 8).round();
    final reach = size.shortestSide * 0.3;
    for (var i = 0; i < rockets; i++) {
      final launch = i * 2.0 / rockets + r(rnd, 0, 0.15);
      final x0 = r(rnd, 0.12, 0.88) * w;
      final x1 = x0 + r(rnd, -0.06, 0.06) * w;
      final y1 = r(rnd, 0.14, 0.42) * h;
      final color = pick(rnd, _fireworks);
      final second = pick(rnd, _fireworks);
      final sparkRnd = Random(rnd.nextInt(1 << 30));
      final time = s - launch;
      if (time <= 0) continue;
      const rise = 0.6;
      if (time < rise) {
        final p = Curves.easeOutCubic.transform(time / rise);
        final head = Offset(x0 + (x1 - x0) * p, h + 10 + (y1 - h - 10) * p);
        final tail = Offset(head.dx - (x1 - x0) * 0.05, head.dy + 34 * unit);
        canvas.drawLine(
          tail,
          head,
          Paint()
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(tail, head, [
              _alpha(color, 0),
              _alpha(color, 0.9),
            ]),
        );
        canvas.drawCircle(head, 2.4, Paint()..color = _paleGold);
        continue;
      }
      final burst = Offset(x1, y1);
      final tb = time - rise;
      final life = (1 - tb / 1.5).clamp(0.0, 1.0);
      if (life <= 0) continue;
      // Kurzer Blitz, dann ein Schein, der langsam vergeht
      final flash = reach * (tb < 0.25 ? 0.25 + tb : 0.5);
      canvas.drawCircle(
        burst,
        flash,
        Paint()
          ..shader = ui.Gradient.radial(burst, flash, [
            _alpha(color, (tb < 0.25 ? 0.5 : 0.22) * life),
            _alpha(color, 0),
          ]),
      );
      const sparks = 46;
      Offset at(double time, double angle, double speed) => Offset(
        burst.dx + cos(angle) * reach * speed * (1 - exp(-3.2 * time)),
        burst.dy +
            sin(angle) * reach * speed * (1 - exp(-3.2 * time)) +
            34 * time * time,
      );
      for (var j = 0; j < sparks; j++) {
        final angle = 2 * pi * j / sparks + r(sparkRnd, -0.06, 0.06);
        final speed = r(sparkRnd, 0.7, 1.0);
        final head = at(tb, angle, speed);
        final tail = at(max(tb - 0.09, 0), angle, speed);
        final twinkle = tb > 0.8 ? 0.55 + 0.45 * sin(tb * 38 + j) : 1.0;
        final c = _alpha(j.isEven ? color : second, life * twinkle);
        canvas.drawLine(
          tail,
          head,
          Paint()
            ..strokeWidth = 2.4 * unit
            ..strokeCap = StrokeCap.round
            ..color = _alpha(c, 0.6),
        );
        canvas.drawCircle(head, 2.2 * unit, Paint()..color = c);
      }
    }
  }

  // ---- Weihnachten: Schnee und funkelnde Sterne -----------------------

  void snow() {
    final rnd = rng(5);
    final count = (w * h / 2600).clamp(80, 260).round();
    final color = dark ? _snowDark : _snowLight;
    for (var i = 0; i < count; i++) {
      final x0 = r(rnd, 0, w);
      final y0 = -10 - r(rnd, 0, 0.9) * h;
      final speed = r(rnd, 0.22, 0.42) * h;
      final radius = r(rnd, 2.6, 7.5) * unit;
      final sway = r(rnd, 0, 2 * pi);
      final spin = r(rnd, -1, 1);
      final y = y0 + speed * s + 0.35 * h * (1 - exp(-s * 2));
      if (y < -12 || y > h + 12) continue;
      final at = Offset(x0 + sin(s * 1.5 + sway) * 18 * unit, y);
      if (radius < 5) {
        canvas.drawCircle(at, radius * 0.75, Paint()..color = color);
        continue;
      }
      _crystal(at, radius * 1.5, s * spin + sway, color);
    }
    // Sterne
    final stars = rng(6);
    for (var i = 0; i < 20; i++) {
      final at = Offset(r(stars, 0.05, 0.95) * w, r(stars, 0.05, 0.8) * h);
      final delay = r(stars, 0, 2.0);
      final life = r(stars, 0.9, 1.4);
      final size = r(stars, 8, 15) * unit;
      final p = (s - delay) / life;
      if (p <= 0 || p >= 1) continue;
      final scale = sin(pi * p);
      final pos = at.translate(0, 20 * (s - delay));
      if (!dark) {
        shape(
          _star,
          pos,
          size * scale * 1.15,
          Paint()..color = _alpha(_deepGold, 0.8),
          rotation: p * 0.8,
        );
      }
      shape(
        _star,
        pos,
        size * scale,
        Paint()..color = _gold,
        rotation: p * 0.8,
      );
    }
  }

  void _crystal(Offset c, double radius, double rotation, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rotation);
    for (var i = 0; i < 6; i++) {
      canvas.drawLine(Offset.zero, Offset(0, -radius), paint);
      canvas.drawLine(
        Offset(0, -radius * 0.55),
        Offset(radius * 0.28, -radius * 0.8),
        paint,
      );
      canvas.drawLine(
        Offset(0, -radius * 0.55),
        Offset(-radius * 0.28, -radius * 0.8),
        paint,
      );
      canvas.rotate(pi / 3);
    }
    canvas.restore();
  }

  // ---- Ostern: hüpfende Eier und Blütenblätter ------------------------

  void eggs() {
    final rnd = rng(7);
    final petals = rng(8);
    for (var i = 0; i < 34; i++) {
      final color = pick(petals, _pastel);
      final x0 = r(petals, 0, w);
      final y0 = -10 - r(petals, 0, 0.8) * h;
      final speed = r(petals, 0.25, 0.4) * h;
      final sway = r(petals, 0, 2 * pi);
      final y = y0 + speed * s + 0.3 * h * (1 - exp(-s * 2));
      if (y < -10 || y > h + 10) continue;
      final at = Offset(x0 + sin(s * 2 + sway) * 14 * unit, y);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(s * 2 + sway);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 9 * unit, height: 5 * unit),
        Paint()..color = _alpha(color, 0.9),
      );
      canvas.restore();
    }
    final count = (w / 70).clamp(5, 12).round();
    for (var i = 0; i < count; i++) {
      final color = _pastel[(i + seed) % _pastel.length];
      final radius = r(rnd, 19, 27) * unit;
      final x = (i + r(rnd, 0.2, 0.8)) / count * w;
      final delay = r(rnd, 0, 0.9);
      final phase = r(rnd, 0, 2 * pi);
      final time = s - delay;
      if (time <= 0) continue;
      final floor = h - radius - 10;
      final start = -radius * 1.4;
      final (y, energy) = _bounce(time, start, floor, 2.4 * h, 0.5);
      final rotation = sin(time * 7 + phase) * 0.3 * energy;
      _easterEgg(Offset(x, y), radius, color, rotation, phase);
    }
  }

  /// Höhe nach [time] Sekunden für etwas, das aus [start] fällt und am
  /// Boden [floor] mit [restitution] springt; dazu, wie lebhaft es noch ist.
  static (double, double) _bounce(
    double time,
    double start,
    double floor,
    double g,
    double restitution,
  ) {
    final fall = sqrt(2 * (floor - start) / g);
    if (time < fall) return (start + 0.5 * g * time * time, 1);
    var left = time - fall;
    var v = g * fall * restitution;
    var hops = 1;
    while (v > 8) {
      final hop = 2 * v / g;
      if (left < hop) {
        return (floor - (v * left - 0.5 * g * left * left), 1 / hops);
      }
      left -= hop;
      v *= restitution;
      hops++;
    }
    return (floor, 0);
  }

  void _easterEgg(
    Offset c,
    double radius,
    Color color,
    double rotation,
    double phase,
  ) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rotation)
      ..scale(radius);
    canvas.drawPath(
      _egg,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(-0.35, -0.5),
          1.8,
          [_shade(color, 0.12), color, _shade(color, -0.12)],
          [0, 0.5, 1],
        ),
    );
    canvas.clipPath(_egg);
    final stripe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.16
      ..strokeJoin = StrokeJoin.round
      ..color = _shade(color, phase > pi ? -0.22 : 0.2);
    final zigzag = Path()..moveTo(-1.1, -0.15);
    for (var i = 0; i < 6; i++) {
      zigzag.lineTo(-0.9 + i * 0.4, i.isEven ? -0.4 : -0.15);
    }
    canvas.drawPath(zigzag, stripe);
    canvas.drawLine(const Offset(-1.1, 0.45), const Offset(1.1, 0.45), stripe);
    final dots = Paint()..color = stripe.color;
    for (final x in [-0.5, 0.0, 0.5]) {
      canvas.drawCircle(Offset(x, 0.15), 0.08, dots);
    }
    canvas.restore();
  }

  // ---- Liebe: Herzen steigen auf --------------------------------------

  void hearts() {
    final rnd = rng(9);
    final count = (w / 14).clamp(26, 60).round();
    for (var i = 0; i < count; i++) {
      final color = pick(rnd, _reds);
      final big = rnd.nextDouble() < 0.15;
      final size = (big ? r(rnd, 26, 38) : r(rnd, 9, 20)) * unit;
      final x0 = r(rnd, 0, w);
      final delay = r(rnd, 0, 1.4);
      final speed = r(rnd, 0.32, 0.55) * h;
      final sway = r(rnd, 0, 2 * pi);
      final time = s - delay;
      if (time <= 0) continue;
      final y = h + size - speed * time;
      if (y < -size * 2) continue;
      final pop = Curves.easeOutBack.transform(min(time / 0.35, 1));
      final at = Offset(x0 + sin(time * 2 + sway) * 16 * unit, y);
      shape(
        _heart,
        at,
        size * pop,
        Paint()..color = _alpha(color, 0.92),
        rotation: sin(time * 2 + sway) * 0.2,
      );
      shape(
        _heart,
        at.translate(-size * 0.32 * pop, -size * 0.3 * pop),
        size * 0.22 * pop,
        Paint()..color = _alpha(_shade(color, 0.25), 0.8),
      );
    }
  }

  // ---- Danke: weiches Funkeln -----------------------------------------

  void sparkles() {
    final rnd = rng(10);
    final main = dark ? _paleGold : _deepGold;
    final soft = dark ? _gold : _gold;
    final count = (w * h / 9000).clamp(24, 60).round();
    for (var i = 0; i < count; i++) {
      final at = Offset(r(rnd, 0.06, 0.94) * w, r(rnd, 0.06, 0.9) * h);
      final delay = r(rnd, 0, 1.6);
      final life = r(rnd, 0.7, 1.0);
      final size = r(rnd, 10, 26) * unit;
      final p = (s - delay) / life;
      if (p <= 0 || p >= 1) continue;
      final scale = sin(pi * p);
      canvas.drawCircle(
        at,
        size * 1.3 * scale,
        Paint()
          ..shader = ui.Gradient.radial(at, max(size * 1.3 * scale, 0.1), [
            _alpha(soft, 0.35),
            _alpha(soft, 0),
          ]),
      );
      shape(
        _sparkle,
        at,
        size * scale,
        Paint()..color = i.isEven ? main : soft,
        rotation: p * 0.6,
      );
    }
    // Glitzer, der langsam aufsteigt
    final glitter = rng(11);
    for (var i = 0; i < 50; i++) {
      final at = Offset(r(glitter, 0, w), r(glitter, 0.3, 1.05) * h);
      final delay = r(glitter, 0, 1.2);
      final time = s - delay;
      if (time <= 0) continue;
      final alpha = (sin(time * 5 + i) * 0.5 + 0.5) * min(time * 3, 1);
      canvas.drawCircle(
        at.translate(0, -40 * time * unit),
        1.6 * unit,
        Paint()..color = _alpha(main, alpha),
      );
    }
  }

  // ---- Viel Glück: Kleeblätter ----------------------------------------

  void clovers() {
    final rnd = rng(12);
    final count = (w / 22).clamp(18, 40).round();
    for (var i = 0; i < count; i++) {
      final color = pick(rnd, _greens);
      final size = r(rnd, 11, 22) * unit;
      final x0 = r(rnd, 0, w);
      final y0 = -size * 2 - r(rnd, 0, 0.75) * h;
      final speed = r(rnd, 0.3, 0.5) * h;
      final sway = r(rnd, 0, 2 * pi);
      final spin = r(rnd, -2.4, 2.4);
      final y = y0 + speed * s + 0.35 * h * (1 - exp(-s * 2));
      if (y < -size * 2 || y > h + size * 2) continue;
      _clover(
        Offset(x0 + sin(s * 1.8 + sway) * 20 * unit, y),
        size,
        color,
        sway + spin * s,
      );
    }
  }

  void _clover(Offset c, double size, Color color, double rotation) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rotation);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(size * 0.15, size * 0.7, size * 0.5, size * 1.1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(size * 0.1, 1.2)
        ..strokeCap = StrokeCap.round
        ..color = _shade(color, -0.1),
    );
    final leaf = Paint()..color = color;
    final vein = Paint()
      ..color = _shade(color, 0.14)
      ..strokeWidth = 0.08
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      canvas
        ..save()
        ..rotate(i * pi / 2 + pi / 4)
        // Herz mit der Spitze zur Mitte
        ..translate(0, -size * 0.48)
        ..scale(size * 0.48);
      canvas.drawPath(_heart, leaf);
      canvas.drawLine(const Offset(0, 0.85), const Offset(0, -0.1), vein);
      canvas.restore();
    }
    canvas.restore();
  }

  // ---- Gute Besserung: Pflaster und kleine Herzen ---------------------

  void getWell() {
    final rnd = rng(13);
    final count = (w / 26).clamp(16, 34).round();
    for (var i = 0; i < count; i++) {
      final plaster = i % 3 == 0;
      final size = (plaster ? r(rnd, 16, 22) : r(rnd, 8, 15)) * unit;
      final x0 = r(rnd, 0, w);
      final y0 = -size * 2 - r(rnd, 0, 0.75) * h;
      final speed = r(rnd, 0.26, 0.42) * h;
      final sway = r(rnd, 0, 2 * pi);
      final spin = r(rnd, -1.2, 1.2);
      final color = pick(rnd, _reds);
      final y = y0 + speed * s + 0.3 * h * (1 - exp(-s * 2));
      if (y < -size * 2 || y > h + size * 2) continue;
      final at = Offset(x0 + sin(s * 1.6 + sway) * 16 * unit, y);
      if (plaster) {
        _plasterAt(at, size, sway + spin * s);
      } else {
        shape(
          _heart,
          at,
          size,
          Paint()..color = _alpha(_shade(color, 0.08), 0.9),
          rotation: sin(s * 2 + sway) * 0.3,
        );
      }
    }
  }

  void _plasterAt(Offset c, double size, double rotation) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rotation);
    final band = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: size * 2.6, height: size),
      Radius.circular(size / 2),
    );
    canvas.drawRRect(band, Paint()..color = _plaster);
    canvas.drawRRect(
      band,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _shade(_plaster, -0.15),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset.zero,
          width: size * 0.9,
          height: size * 0.68,
        ),
        Radius.circular(size * 0.12),
      ),
      Paint()..color = _shade(_plaster, 0.12),
    );
    final hole = Paint()..color = _shade(_plaster, -0.12);
    for (final dx in [-0.9, -0.7, 0.7, 0.9]) {
      for (final dy in [-0.15, 0.15]) {
        canvas.drawCircle(Offset(dx * size, dy * size), size * 0.05, hole);
      }
    }
    canvas.restore();
  }

  // ---- Prost: Perlen steigen auf und platzen --------------------------

  void bubbles() {
    final rnd = rng(14);
    final color = dark ? _champagneDark : _champagne;
    final count = (w / 9).clamp(36, 90).round();
    for (var i = 0; i < count; i++) {
      final radius = r(rnd, 3.5, 14) * unit;
      final x0 = r(rnd, 0, w);
      final delay = r(rnd, 0, 1.1);
      final v = r(rnd, 0.3, 0.5) * h;
      final a = r(rnd, 0.15, 0.35) * h;
      final popAt = r(rnd, 0.05, 0.55) * h;
      final phase = r(rnd, 0, 2 * pi);
      final time = s - delay;
      if (time <= 0) continue;
      final y = h + radius - (v * time + 0.5 * a * time * time);
      final x = x0 + sin(time * 5 + phase) * 5 * unit;
      if (y < popAt) {
        // Platzen: ein Ring, der wächst und vergeht
        final tPop = sqrt(
          max(0, (v * v + 2 * a * (h + radius - popAt))),
        ); // Geschwindigkeit beim Platzen
        final since = (popAt - y) / max(tPop, 1);
        if (since > 0.18) continue;
        final p = since / 0.18;
        canvas.drawCircle(
          Offset(x, popAt),
          radius * (1 + p * 0.8),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4 * (1 - p)
            ..color = _alpha(color, 1 - p),
        );
        continue;
      }
      final at = Offset(x, y);
      canvas.drawCircle(at, radius, Paint()..color = _alpha(color, 0.22));
      canvas.drawCircle(
        at,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.4, radius * 0.14)
          ..color = color,
      );
      canvas.drawCircle(
        at.translate(-radius * 0.38, -radius * 0.38),
        radius * 0.22,
        Paint()..color = _alpha(_shade(color, 0.3), 0.9),
      );
    }
  }

  // ---- Halloween: Fledermäuse vor einem orangen Schein ----------------

  void bats() {
    final env = (min(t / 0.15, 1.0) * min((1 - t) / 0.25, 1.0)).clamp(0.0, 1.0);
    final moon = Offset(w * 0.78, h * 0.2);
    final glow = size.shortestSide * 0.45;
    canvas.drawCircle(
      moon,
      glow,
      Paint()
        ..shader = ui.Gradient.radial(
          moon,
          glow,
          [
            _alpha(_pumpkin, 0.45 * env),
            _alpha(_pumpkin, 0.12 * env),
            _alpha(_pumpkin, 0),
          ],
          [0, 0.5, 1],
        ),
    );
    final rnd = rng(15);
    final color = dark ? _batDark : _batLight;
    final count = (w / 45).clamp(9, 18).round();
    for (var i = 0; i < count; i++) {
      final fromLeft = i.isEven;
      final size = r(rnd, 17, 30) * unit;
      final delay = r(rnd, 0, 1.2);
      final speed = r(rnd, 0.32, 0.55) * max(w, 500);
      final y0 = r(rnd, 0.1, 0.85) * h;
      final lift = r(rnd, -0.12, 0.12) * h;
      final phase = r(rnd, 0, 2 * pi);
      final time = s - delay;
      if (time <= 0) continue;
      final dx = speed * time;
      final x = fromLeft ? -size * 2 + dx : w + size * 2 - dx;
      if (x < -size * 3 || x > w + size * 3) continue;
      final y = y0 + sin(time * 2.4 + phase) * 26 * unit + lift * time;
      _bat(Offset(x, y), size, color, sin(time * 17 + phase), !fromLeft);
    }
  }

  void _bat(Offset c, double size, Color color, double flap, bool mirrored) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(mirrored ? -size : size, size);
    final paint = Paint()..color = color;
    final tip = -0.35 - flap * 0.45;
    for (final side in [-1.0, 1.0]) {
      final wing = Path()
        ..moveTo(0.12 * side, -0.08)
        ..quadraticBezierTo(0.55 * side, tip - 0.15, 1.05 * side, tip)
        ..quadraticBezierTo(
          0.9 * side,
          tip + 0.3,
          0.78 * side,
          0.18 + tip * 0.2,
        )
        ..quadraticBezierTo(0.62 * side, 0.02, 0.5 * side, 0.2 + tip * 0.1)
        ..quadraticBezierTo(0.35 * side, 0.05, 0.12 * side, 0.22)
        ..close();
      canvas.drawPath(wing, paint);
    }
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 0.05), width: 0.34, height: 0.5),
      paint,
    );
    // Kopf mit Ohren
    canvas.drawPath(
      Path()
        ..moveTo(-0.12, -0.12)
        ..lineTo(-0.13, -0.36)
        ..lineTo(-0.04, -0.22)
        ..lineTo(0.04, -0.22)
        ..lineTo(0.13, -0.36)
        ..lineTo(0.12, -0.12)
        ..close(),
      paint,
    );
    final eye = Paint()..color = _pumpkin;
    canvas.drawCircle(const Offset(-0.05, -0.15), 0.035, eye);
    canvas.drawCircle(const Offset(0.05, -0.15), 0.035, eye);
    canvas.restore();
  }

  // ---- Pew pew: Laserstrahlen über abgedunkelter Fläche ---------------

  void lasers() {
    final env = (min(t / 0.12, 1.0) * min((1 - t) / 0.2, 1.0)).clamp(0.0, 1.0);
    nightSky(env);
    final rnd = rng(16);
    final length = size.longestSide * 1.6;
    for (final origin in [Offset(w * 0.25, -8), Offset(w * 0.75, -8)]) {
      for (var i = 0; i < 6; i++) {
        final color = pick(rnd, _lasers);
        final base = pi / 2 + (i - 2.5) * 0.26;
        final swing = r(rnd, 0.35, 0.7);
        final speed = r(rnd, 1.6, 2.6);
        final phase = r(rnd, 0, 2 * pi);
        final angle = base + sin(s * speed + phase) * swing;
        final flicker = 0.75 + 0.25 * sin(s * 23 + i * 1.7);
        final end = origin + Offset(cos(angle), sin(angle)) * length;
        final normal = Offset(-sin(angle), cos(angle));
        final spread = 10 * unit;
        final beam = Path()
          ..moveTo(origin.dx, origin.dy)
          ..lineTo(end.dx + normal.dx * spread, end.dy + normal.dy * spread)
          ..lineTo(end.dx - normal.dx * spread, end.dy - normal.dy * spread)
          ..close();
        canvas.drawPath(
          beam,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(origin, end, [
              _alpha(color, 0.95 * env * flicker),
              _alpha(color, 0),
            ]),
        );
        canvas.drawLine(
          origin,
          origin + (end - origin) * 0.45,
          Paint()
            ..strokeWidth = 1.2
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(
              origin,
              origin + (end - origin) * 0.45,
              [_alpha(_paleGold, 0.9 * env), _alpha(_paleGold, 0)],
            ),
        );
      }
      final core = 26 * unit;
      canvas.drawCircle(
        origin,
        core,
        Paint()
          ..shader = ui.Gradient.radial(origin, core, [
            _alpha(_paleGold, 0.9 * env),
            _alpha(_paleGold, 0),
          ]),
      );
    }
  }
}
