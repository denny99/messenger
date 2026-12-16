import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Messenger: gemeinsame Bewegungen der eigenen Bausteine (Fenster über der
/// Eingabe, Knöpfe, Leisten, Kacheln). Kurz und ruhig, ohne Federn. Ist
/// „Bewegung reduzieren“ an (`MediaQuery.disableAnimations`), springt alles
/// sofort.
abstract final class Motion {
  /// Kleine Wechsel: Symbole, Knöpfe, Druck auf eine Kachel.
  static const fast = Duration(milliseconds: 150);

  /// Fenster und Leisten erscheinen.
  static const medium = Duration(milliseconds: 200);

  /// Fenster und Leisten verschwinden, etwas schneller als sie kommen.
  static const exit = Duration(milliseconds: 150);

  static const Curve curve = Curves.easeOutCubic;

  /// Wie weit ein Fenster beim Erscheinen von unten heraufgleitet.
  static const panelRise = 12.0;

  /// Startgröße eines Fensters beim Erscheinen.
  static const panelScale = 0.96;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [duration], oder null bei „Bewegung reduzieren“.
  static Duration of(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;
}

/// Wechselt ein kleines Element (Symbol, Logo, Knopf) mit Blenden und
/// leichtem Skalieren, auf Wunsch mit einer kleinen Drehung. Gewechselt
/// wird, sobald sich Typ oder Key von [child] ändern: Aufrufer geben dem
/// Kind daher einen Key (`ValueKey(icon)`, `ValueKey(roomId)`).
class MotionSwitcher extends StatelessWidget {
  final Widget child;

  /// Größe, mit der das neue Kind beginnt.
  final double scale;

  /// Drehung (in Umdrehungen), aus der das neue Kind kommt.
  final double turns;

  final Duration duration;

  /// Wo altes und neues Kind während des Wechsels übereinanderliegen (und
  /// von wo aus sie wachsen), etwa links für einen Titel.
  final Alignment alignment;

  /// Füllt den verfügbaren Platz (ganze Seiten, Verlauf): die Kinder
  /// bekommen dieselben festen Maße wie der Wechsler.
  final bool expand;

  const MotionSwitcher({
    required this.child,
    this.scale = 0.7,
    this.turns = 0,
    this.duration = Motion.fast,
    this.alignment = Alignment.center,
    this.expand = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, duration),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    layoutBuilder: (current, previous) => Stack(
      alignment: alignment,
      fit: expand ? StackFit.expand : StackFit.loose,
      children: [...previous, ?current],
    ),
    transitionBuilder: (child, animation) {
      var result = child;
      if (scale != 1) {
        result = ScaleTransition(
          scale: Tween(begin: scale, end: 1.0).animate(animation),
          alignment: alignment,
          child: result,
        );
      }
      if (turns != 0) {
        result = RotationTransition(
          turns: Tween(begin: turns, end: 0.0).animate(animation),
          child: result,
        );
      }
      return FadeTransition(opacity: animation, child: result);
    },
    child: child,
  );
}

/// Ein Fenster über der Eingabe (Emojis, Anhängen, Kanalwahl, Senden):
/// erscheint mit Blenden, kurzem Gleiten von unten und leichtem Wachsen von
/// [alignment] aus, und geht genauso. Ein Wechsel zwischen zwei Fenstern
/// blendet über. [child] `null` heißt: kein Fenster. Die Kinder brauchen
/// einen Key je Fenster.
class MotionPanelSwitcher extends StatelessWidget {
  final Widget? child;

  /// Die Ecke, an der das Fenster an der Eingabe hängt.
  final Alignment alignment;

  const MotionPanelSwitcher({
    required this.child,
    this.alignment = Alignment.bottomLeft,
    super.key,
  });

  static const _emptyKey = ValueKey('motion-panel-empty');

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, Motion.medium),
    reverseDuration: Motion.of(context, Motion.exit),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    layoutBuilder: (current, previous) => Stack(
      alignment: alignment,
      clipBehavior: Clip.none,
      children: [...previous, ?current],
    ),
    transitionBuilder: (child, animation) => PanelTransition(
      animation: animation,
      alignment: alignment,
      child: child,
    ),
    child: child ?? const SizedBox.shrink(key: _emptyKey),
  );
}

/// Blenden, Gleiten und Wachsen eines Fensters nach [animation] (0 = weg,
/// 1 = da). Solange es geht, nimmt es keine Tipps mehr an.
class PanelTransition extends StatelessWidget {
  final Animation<double> animation;
  final Alignment alignment;
  final Widget child;

  const PanelTransition({
    required this.animation,
    required this.child,
    this.alignment = Alignment.bottomLeft,
    super.key,
  });

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: animation,
    child: AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = animation.value;
        final leaving =
            animation.status == AnimationStatus.reverse ||
            animation.status == AnimationStatus.dismissed;
        return IgnorePointer(
          ignoring: leaving,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * Motion.panelRise),
            child: Transform.scale(
              scale: Motion.panelScale + (1 - Motion.panelScale) * t,
              alignment: alignment,
              child: child,
            ),
          ),
        );
      },
    ),
  );
}

/// Eine Leiste, die erscheint und verschwindet (Antwort, Anhänge, geplante
/// Nachrichten …): sie klappt mit Blenden auf und zu, statt zu springen.
/// [child] `null` heißt: keine Leiste. Wechselt nur der Inhalt, gibt es
/// keine Bewegung.
class MotionReveal extends StatelessWidget {
  final Widget? child;

  /// Oben: die Leiste hängt oben und klappt nach unten auf.
  final Alignment alignment;

  /// Richtung des Auf- und Zuklappens: senkrecht für Leisten, waagerecht
  /// für Teile einer Zeile (Uhrzeit, „bearbeitet“, Hinweise im Chatkopf).
  final Axis axis;

  const MotionReveal({
    required this.child,
    this.alignment = Alignment.topCenter,
    this.axis = Axis.vertical,
    super.key,
  });

  static const _hiddenKey = ValueKey('motion-reveal-hidden');
  static const _shownKey = ValueKey('motion-reveal-shown');

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      reverseDuration: Motion.of(context, Motion.exit),
      switchInCurve: Motion.curve,
      switchOutCurve: Motion.curve,
      layoutBuilder: (current, previous) => Stack(
        alignment: alignment,
        fit: StackFit.passthrough,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => SizeTransition(
        sizeFactor: animation,
        axis: axis,
        alignment: alignment,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: child == null
          ? const SizedBox.shrink(key: _hiddenKey)
          : KeyedSubtree(key: _shownKey, child: child),
    );
  }
}

/// Ein Element, das neu in eine Liste kommt (die neue Nachricht im
/// Verlauf): ist [animate] beim ersten Bauen gesetzt, klappt es mit Blenden
/// auf, sonst steht es sofort da. Spätere Änderungen von [animate] wirken
/// nicht mehr, so gleitet beim Scrollen nichts erneut herein. Geschnitten
/// wird nur während der Bewegung, danach darf das Kind überstehen.
class MotionEnter extends StatefulWidget {
  final bool animate;
  final Widget child;

  /// Oben (Standard): das Kind hängt an der Oberkante und gleitet von unten
  /// herein, während die Zeile wächst.
  final Alignment alignment;

  const MotionEnter({
    required this.animate,
    required this.child,
    this.alignment = Alignment.topCenter,
    super.key,
  });

  @override
  State<MotionEnter> createState() => _MotionEnterState();
}

class _MotionEnterState extends State<MotionEnter>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  late final Animation<double> _curved;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) return;
    final controller = _controller = AnimationController(
      vsync: this,
      duration: Motion.medium,
    );
    _curved = CurvedAnimation(parent: controller, curve: Motion.curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = _controller;
    if (controller == null || _started) return;
    _started = true;
    final duration = Motion.of(context, Motion.medium);
    if (duration == Duration.zero) {
      controller.value = 1;
    } else {
      controller
        ..duration = duration
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    return AnimatedBuilder(
      animation: controller,
      child: FadeTransition(opacity: _curved, child: widget.child),
      builder: (context, child) => ClipRect(
        clipBehavior: controller.isCompleted ? Clip.none : Clip.hardEdge,
        child: Align(
          alignment: widget.alignment,
          heightFactor: _curved.value,
          child: child,
        ),
      ),
    );
  }
}

/// Erscheint und verschwindet mit Blenden und Skalieren, ohne Platz
/// freizugeben oder zu nehmen (schwebende Knöpfe wie „nach unten“).
class MotionPop extends StatelessWidget {
  final bool visible;
  final Widget child;
  final Alignment alignment;

  const MotionPop({
    required this.visible,
    required this.child,
    this.alignment = Alignment.center,
    super.key,
  });

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, Motion.fast),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.6, end: 1.0).animate(animation),
        alignment: alignment,
        child: child,
      ),
    ),
    child: visible
        ? KeyedSubtree(key: const ValueKey('motion-pop-shown'), child: child)
        : const SizedBox.shrink(key: ValueKey('motion-pop-hidden')),
  );
}

/// Kachel, die beim Drücken leicht kleiner und mit der Maus darüber leicht
/// größer wird (Anhängen, Sticker, Emojis). Ändert nichts an Tipps und
/// Gesten: sie hört nur mit.
class PressScale extends StatefulWidget {
  final Widget child;
  final double pressedScale;
  final double hoverScale;

  const PressScale({
    required this.child,
    this.pressedScale = 0.95,
    this.hoverScale = 1.03,
    super.key,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _hovered = false;
  bool _pressed = false;
  Offset? _down;

  void _setPressed(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    opaque: false,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Listener(
      onPointerDown: (event) {
        _down = event.position;
        _setPressed(true);
      },
      // Wer zu scrollen beginnt, drückt nicht mehr.
      onPointerMove: (event) {
        final down = _down;
        if (down != null && (event.position - down).distance > kTouchSlop) {
          _setPressed(false);
        }
      },
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed
            ? widget.pressedScale
            : _hovered
            ? widget.hoverScale
            : 1.0,
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        child: widget.child,
      ),
    ),
  );
}

/// Wechselt die Kopfleiste einer Seite (etwa zur Auswahlleiste) mit Blenden
/// und kurzem Gleiten von oben. [mode] sagt, welche Leiste gerade gilt;
/// gewechselt wird, wenn er sich ändert.
class MotionAppBarSwitcher extends StatelessWidget
    implements PreferredSizeWidget {
  final Object mode;
  final PreferredSizeWidget child;

  const MotionAppBarSwitcher({
    required this.mode,
    required this.child,
    super.key,
  });

  @override
  Size get preferredSize => child.preferredSize;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, Motion.medium),
    reverseDuration: Motion.of(context, Motion.exit),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.passthrough, children: [...previous, ?current]),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, -0.25),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
    child: KeyedSubtree(key: ValueKey(mode), child: child),
  );
}

/// Blendet zwischen zwei größeren Inhalten über (Laden → Inhalt, Video ↔
/// Bild), ohne zu skalieren. Die Kinder bekommen die Maße so, als stünden
/// sie allein da. Gewechselt wird, wenn sich Typ oder Key von [child]
/// ändern.
class MotionCrossFade extends StatelessWidget {
  final Widget child;
  final Duration duration;

  const MotionCrossFade({
    required this.child,
    this.duration = Motion.medium,
    super.key,
  });

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, duration),
    reverseDuration: Motion.of(context, Motion.exit),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    layoutBuilder: (current, previous) => Stack(
      alignment: Alignment.center,
      fit: StackFit.passthrough,
      children: [...previous, ?current],
    ),
    child: child,
  );
}

/// Eine Decke über allem (Sperrbildschirm, Schutz im App-Umschalter): sie
/// liegt sofort da, damit nichts durchscheint, und blendet beim Gehen aus.
/// [child] `null` heißt: keine Decke. Solange sie geht, nimmt sie keine
/// Tipps mehr an.
class MotionCover extends StatelessWidget {
  final Widget? child;

  const MotionCover({required this.child, super.key});

  static const _hiddenKey = ValueKey('motion-cover-hidden');
  static const _shownKey = ValueKey('motion-cover-shown');

  @override
  Widget build(BuildContext context) {
    final child = this.child;
    return AnimatedSwitcher(
      duration: Duration.zero,
      reverseDuration: Motion.of(context, Motion.exit),
      switchOutCurve: Motion.curve,
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) => IgnorePointer(
            ignoring: animation.status == AnimationStatus.reverse,
            child: child,
          ),
        ),
      ),
      child: child == null
          ? const SizedBox.shrink(key: _hiddenKey)
          : KeyedSubtree(key: _shownKey, child: child),
    );
  }
}

/// Für `Image.frameBuilder`: Ein Bild, das erst noch entschlüsselt wird,
/// blendet ein; eines, das schon im Zwischenspeicher liegt, steht sofort da
/// (kein Flackern beim Neubauen).
Widget motionImageFrame(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded) return child;
  return AnimatedOpacity(
    opacity: frame == null ? 0 : 1,
    duration: Motion.of(context, Motion.fast),
    curve: Motion.curve,
    child: child,
  );
}

/// Schüttelt [child] kurz waagerecht, sobald sich [trigger] ändert (etwa
/// eine falsche PIN). Bei „Bewegung reduzieren“ bleibt es still.
class MotionShake extends StatefulWidget {
  final Object? trigger;
  final Widget child;

  /// Weiteste Auslenkung in logischen Pixeln.
  final double distance;

  const MotionShake({
    required this.trigger,
    required this.child,
    this.distance = 6,
    super.key,
  });

  static const duration = Duration(milliseconds: 300);

  @override
  State<MotionShake> createState() => _MotionShakeState();
}

class _MotionShakeState extends State<MotionShake>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: MotionShake.duration,
  );

  @override
  void didUpdateWidget(MotionShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger && !Motion.reduced(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = _controller.value;
      // Drei Ausschläge, die nach hinten abklingen.
      final dx = t == 0 || t == 1
          ? 0.0
          : sin(t * 3 * 2 * pi) * widget.distance * (1 - t);
      return Transform.translate(offset: Offset(dx, 0), child: child);
    },
  );
}

/// Überblendet größere Inhalte ohne Skalieren: Laden → Inhalt, Schritte
/// einer Anmeldung, ein Text, der sich ändert. Die Größe gleitet mit, statt
/// zu springen. Gewechselt wird, sobald sich Typ oder Key von [child]
/// ändern: Aufrufer geben dem Kind daher einen Key.
class MotionFade extends StatelessWidget {
  final Widget child;

  /// Wo alter und neuer Inhalt während des Wechsels übereinander liegen und
  /// woran die Größe hängt.
  final AlignmentGeometry alignment;

  /// Größe mitgleiten lassen. Aus für Inhalte, die ohnehin den ganzen Platz
  /// nehmen (Listen als Seiteninhalt).
  final bool animateSize;

  /// Aus: der alte Inhalt verschwindet sofort, nur der neue blendet ein.
  /// Für Inhalte, die nicht zweimal im Baum stehen dürfen (Formulare mit
  /// `GlobalKey`, Eingabefelder mit Controllern, die beim Wechsel
  /// weggeworfen werden).
  final bool crossFade;

  const MotionFade({
    required this.child,
    this.alignment = AlignmentDirectional.topStart,
    this.animateSize = true,
    this.crossFade = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final switcher = AnimatedSwitcher(
      duration: Motion.of(context, Motion.medium),
      reverseDuration: Motion.of(context, Motion.exit),
      switchInCurve: Motion.curve,
      switchOutCurve: Motion.curve,
      layoutBuilder: (current, previous) => crossFade
          ? Stack(alignment: alignment, children: [...previous, ?current])
          : current ?? const SizedBox.shrink(),
      child: child,
    );
    if (!animateSize) return switcher;
    return MotionSize(alignment: alignment, child: switcher);
  }
}

/// Lässt die Größe von [child] gleiten, wenn sein Inhalt wächst oder
/// schrumpft. Bei „Bewegung reduzieren“ springt sie: ein `AnimatedSize` mit
/// Dauer null stößt mitten im Layout ein neues Layout an.
class MotionSize extends StatelessWidget {
  final Widget child;
  final AlignmentGeometry alignment;
  final Duration duration;

  const MotionSize({
    required this.child,
    this.alignment = Alignment.topCenter,
    this.duration = Motion.medium,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, this.duration);
    if (duration == Duration.zero) return child;
    return AnimatedSize(
      duration: duration,
      curve: Motion.curve,
      alignment: alignment,
      child: child,
    );
  }
}

/// Wechselt Farbe, Gewicht oder Größe eines Textes weich (etwa fett und
/// farbig bei Ungelesenem). [style] ergänzt den umgebenden Textstil, wie es
/// `Text.style` täte; `null`-Felder behalten ihn.
class MotionTextStyle extends StatelessWidget {
  final TextStyle style;
  final Widget child;

  const MotionTextStyle({required this.style, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    final parent = DefaultTextStyle.of(context);
    return AnimatedDefaultTextStyle(
      style: parent.style.merge(style),
      textAlign: parent.textAlign,
      softWrap: parent.softWrap,
      overflow: parent.overflow,
      maxLines: parent.maxLines,
      textWidthBasis: parent.textWidthBasis,
      textHeightBehavior: parent.textHeightBehavior,
      duration: Motion.of(context, Motion.fast),
      curve: Motion.curve,
      child: child,
    );
  }
}
