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

  const MotionSwitcher({
    required this.child,
    this.scale = 0.7,
    this.turns = 0,
    this.duration = Motion.fast,
    super.key,
  });

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.of(context, duration),
    switchInCurve: Motion.curve,
    switchOutCurve: Motion.curve,
    transitionBuilder: (child, animation) {
      Widget result = ScaleTransition(
        scale: Tween(begin: scale, end: 1.0).animate(animation),
        child: child,
      );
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

  const MotionReveal({
    required this.child,
    this.alignment = Alignment.topCenter,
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
        alignment: alignment,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: child == null
          ? const SizedBox.shrink(key: _hiddenKey)
          : KeyedSubtree(key: _shownKey, child: child),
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
