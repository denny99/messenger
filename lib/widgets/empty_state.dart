import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Messenger (Leere Seiten): welche Laune das Logo zeigt.
enum EmptyStateKind {
  /// „Noch nichts hier“: das Logo wippt und winkt.
  empty,

  /// Suche ohne Treffer: das Logo schaut auf eine kreisende Lupe.
  noResults,

  /// Keine Verbindung: das Logo schläft, „Z“s steigen auf.
  offline,
}

/// Messenger (Leere Seiten): kleines Omnigram-Logo mit Gesicht und kurzem
/// Text für leere Listen, Suchen ohne Treffer und fehlende Verbindung.
///
/// Die Bewegung ist langsam und leise; mit „Animationen reduzieren“
/// (`MediaQuery.disableAnimationsOf`) steht das Bild still.
class EmptyState extends StatefulWidget {
  final EmptyStateKind kind;
  final String text;
  final String? detail;

  /// Kantenlänge des Logos; Lupe und „Z“s ragen darüber hinaus.
  final double logoSize;

  /// Text auf einer Fläche, etwa über dem Hintergrundbild im Chat.
  final bool framed;

  /// Unter dem Text, etwa ein Ladekreis oder ein Knopf.
  final Widget? child;

  const EmptyState({
    required this.kind,
    required this.text,
    this.detail,
    this.logoSize = 96,
    this.framed = false,
    this.child,
    super.key,
  });

  /// Pfade der Bilder (Quelle: assets/logo/empty/_src/gen.py).
  static const faceAwake = 'assets/logo/empty/logo_face_awake.png';
  static const faceCurious = 'assets/logo/empty/logo_face_curious.png';
  static const faceAsleep = 'assets/logo/empty/logo_face_asleep.png';
  static const magnifier = 'assets/logo/empty/logo_magnifier.png';
  static const letterZ = 'assets/logo/empty/logo_z.png';

  /// Dauer einer Runde je Laune: langsam, damit es nicht ablenkt.
  static Duration periodOf(EmptyStateKind kind) => switch (kind) {
    EmptyStateKind.empty => const Duration(milliseconds: 3600),
    EmptyStateKind.noResults => const Duration(milliseconds: 4200),
    EmptyStateKind.offline => const Duration(milliseconds: 5400),
  };

  /// Stand des Standbilds (0–1): aufrecht, beim Schlafen zwei „Z“s gut zu
  /// sehen.
  static double stillPhaseOf(EmptyStateKind kind) =>
      kind == EmptyStateKind.offline ? 0.2 : 0.0;

  @override
  State<EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<EmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: EmptyState.periodOf(widget.kind),
    value: EmptyState.stillPhaseOf(widget.kind),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(EmptyState oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind) {
      _controller.duration = EmptyState.periodOf(widget.kind);
      _syncMotion();
    }
  }

  void _syncMotion() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = EmptyState.stillPhaseOf(widget.kind);
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = widget.detail;
    Widget texts = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.text,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
    if (widget.framed) {
      texts = DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer.withAlpha(230),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: texts,
        ),
      );
    }
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => EmptyStateLogo(
                  kind: widget.kind,
                  phase: _controller.value,
                  size: widget.logoSize,
                ),
              ),
            ),
            const SizedBox(height: 16),
            texts,
            if (widget.child != null) ...[
              const SizedBox(height: 16),
              widget.child!,
            ],
          ],
        ),
      ),
    );
    // In einer Liste (unbegrenzte Höhe) einfach mittig, sonst scrollbar,
    // damit nichts überläuft, wenn die Tastatur Platz nimmt.
    return LayoutBuilder(
      builder: (context, constraints) => constraints.hasBoundedHeight
          ? Center(child: SingleChildScrollView(child: content))
          : Center(child: content),
    );
  }
}

/// Das Logo mit Gesicht und Zubehör zum Zeitpunkt [phase] (0–1) einer Runde.
class EmptyStateLogo extends StatelessWidget {
  final EmptyStateKind kind;
  final double phase;
  final double size;

  const EmptyStateLogo({
    required this.kind,
    required this.phase,
    this.size = 96,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final turn = 2 * math.pi * phase;
    // Platz für Lupe (rechts unten) und „Z“s (oben rechts).
    final pad = EdgeInsets.only(
      top: size * 0.42,
      right: size * 0.3,
      left: size * 0.3,
      bottom: size * 0.12,
    );
    final children = <Widget>[];
    var lift = 0.0;
    var tilt = 0.0;
    var scale = 1.0;
    final String face;
    switch (kind) {
      case EmptyStateKind.empty:
        face = EmptyState.faceAwake;
        lift = (math.sin(turn) + 1) / 2 * size * 0.07;
        tilt = math.sin(turn * 2) * 0.05;
      case EmptyStateKind.noResults:
        face = EmptyState.faceCurious;
        tilt = math.sin(turn) * 0.025;
      case EmptyStateKind.offline:
        face = EmptyState.faceAsleep;
        scale = 1 + math.sin(turn) * 0.025;
    }
    // Weicher Schatten am Boden: kleiner, wenn das Logo hochwippt.
    final shadowWidth = size * (0.7 - lift / size * 1.6);
    children.add(
      Positioned(
        left: pad.left + (size - shadowWidth) / 2,
        top: pad.top + size + size * 0.03,
        child: Container(
          width: shadowWidth,
          height: size * 0.05,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.all(Radius.elliptical(size, size)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(45),
                blurRadius: size * 0.05,
              ),
            ],
          ),
        ),
      ),
    );
    children.add(
      Positioned(
        left: pad.left,
        top: pad.top - lift,
        child: Transform.rotate(
          angle: tilt,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: Image.asset(face, width: size, height: size),
          ),
        ),
      ),
    );
    if (kind == EmptyStateKind.noResults) {
      // Die Lupe kreist langsam vor dem Logo, leicht schräg.
      final glass = size * 0.6;
      final r = size * 0.06;
      children.add(
        Positioned(
          left: pad.left + size * 0.62 + math.cos(turn) * r,
          top: pad.top + size * 0.5 + math.sin(turn) * r,
          child: Transform.rotate(
            angle: math.sin(turn) * 0.12,
            child: Image.asset(
              EmptyState.magnifier,
              width: glass,
              height: glass,
            ),
          ),
        ),
      );
    }
    if (kind == EmptyStateKind.offline) {
      // Drei „Z“s steigen nacheinander rechts oben auf und verblassen.
      for (var i = 0; i < 3; i++) {
        final p = (phase + i / 3) % 1;
        final z = size * (0.17 + 0.15 * p);
        children.add(
          Positioned(
            left:
                pad.left +
                size * (0.7 + 0.32 * p) +
                math.sin(p * 2 * math.pi) * size * 0.04,
            top: pad.top + size * (0.08 - 0.46 * p),
            child: Opacity(
              opacity: math.sin(p * math.pi).clamp(0.0, 1.0),
              child: Image.asset(EmptyState.letterZ, width: z, height: z),
            ),
          ),
        );
      }
    }
    return SizedBox(
      width: pad.horizontal + size,
      height: pad.vertical + size,
      child: Stack(clipBehavior: Clip.none, children: children),
    );
  }
}
