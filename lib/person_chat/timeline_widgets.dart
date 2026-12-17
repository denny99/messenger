import 'dart:async';
import 'dart:ui' as ui;

import 'package:fluffychat/config/app_config.dart';
import 'package:fluffychat/config/themes.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_look.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:fluffychat/utils/account_config.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/mxc_image.dart';
import 'package:fluffychat/widgets/typing_animation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'chat_background.dart';

/// Widgets des gemischten Verlaufs im Personen-Chat, nachgebaut aus dem
/// Einzelchat (lib/pages/chat/), der wegfällt.

/// Wer gerade tippt, über alle Räume der Person, je mit dem Logo des Netzes
/// (vgl. `TypingIndicators` im Einzelchat, das nur einen Raum kennt).
class PersonTypingIndicators extends StatelessWidget {
  final List<Room> rooms;

  /// Netz je Raum-ID, für das kleine Logo neben dem Bild.
  final Map<String, ChatNetwork> networks;

  const PersonTypingIndicators({
    required this.rooms,
    required this.networks,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    if (rooms.isEmpty) return const SizedBox.shrink();
    final client = rooms.first.client;
    final roomIds = {for (final r in rooms) r.id};
    return StreamBuilder<Object>(
      stream: client.onSync.stream.where(
        (update) => roomIds.any(
          (id) =>
              update.rooms?.join?[id]?.ephemeral?.any(
                (e) => e.type == 'm.typing',
              ) ??
              false,
        ),
      ),
      builder: (context, _) {
        final typing = <(User, ChatNetwork?)>[
          for (final room in rooms)
            for (final user in room.typingUsers)
              if (user.id != client.userID) (user, networks[room.id]),
        ];
        return _TypingRow(typing);
      },
    );
  }
}

class _TypingRow extends StatelessWidget {
  final List<(User, ChatNetwork?)> typing;

  const _TypingRow(this.typing);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const avatarSize = Avatar.defaultSize / 2;
    final first = typing.firstOrNull;
    final network = first?.$2;
    return Container(
      width: double.infinity,
      alignment: Alignment.center,
      child: AnimatedContainer(
        // Messenger: volle Breite wie die Nachrichten (message.dart).
        height: typing.isEmpty ? 0 : avatarSize + 8,
        duration: FluffyThemes.animationDuration,
        curve: FluffyThemes.animationCurve,
        alignment: Alignment.topLeft,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(),
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        child: Row(
          children: [
            SizedBox(
              height: avatarSize,
              width: Avatar.defaultSize,
              child: Stack(
                children: [
                  if (first != null)
                    Avatar(
                      size: avatarSize,
                      mxContent: first.$1.avatarUrl,
                      name: first.$1.calcCleanDisplayname(),
                    ),
                  if (typing.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Avatar(
                        size: avatarSize,
                        mxContent: typing.length == 2
                            ? typing.last.$1.avatarUrl
                            : null,
                        name: typing.length == 2
                            ? typing.last.$1.calcCleanDisplayname()
                            : '+${typing.length - 1}',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: const BorderRadius.all(
                Radius.circular(AppConfig.borderRadius),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: typing.isEmpty ? null : const TypingAnimation(),
              ),
            ),
            if (network != null) ...[
              const SizedBox(width: 6),
              NetworkLogo(network, size: 13),
            ],
          ],
        ),
      ),
    );
  }
}

/// Hintergrund hinter Verlauf und Eingabe ([TimelineBackdropArea]): die Saison-Szene, wenn der Saison-Look an ist,
/// sonst das Hintergrundbild des Kontos. Zeichnet neu, sobald sich die Einstellung ändert, nach Mitternacht und beim
/// Zurückkehren in die App (dann kann eine andere Saison gelten).
///
/// Messenger (Hintergrund je Chat): hat der Chat mit den Einzelchats [chatIds] einen eigenen Hintergrund
/// ([ChatBackgrounds]), gilt der statt des allgemeinen.
class TimelineBackdrop extends StatefulWidget {
  final Client client;

  /// IDs der Einzelchats des offenen Chats ([ContactChat.userId]), leer für keinen eigenen Hintergrund.
  final List<String> chatIds;

  const TimelineBackdrop(this.client, {this.chatIds = const [], super.key});

  /// Liegt etwas hinter dem Verlauf? Dann zeigen die Blasen sich wie über einem Hintergrundbild (`wallpaperMode`).
  static bool isSet(Client client, {List<String> chatIds = const []}) =>
      switch (ChatBackgrounds.of(client, chatIds)) {
        final own? => own.kind != ChatBackgroundKind.none,
        null => SeasonLook.enabled || TimelineWallpaper.isSet(client),
      };

  /// Ändert sich der Saison-Look oder ein eigener Hintergrund, ändert sich womöglich [isSet].
  static final Listenable changes = Listenable.merge([
    SeasonLook.changes,
    ChatBackgrounds.changes,
  ]);

  @override
  State<TimelineBackdrop> createState() => _TimelineBackdropState();
}

class _TimelineBackdropState extends State<TimelineBackdrop>
    with WidgetsBindingObserver {
  Timer? _midnight;
  StreamSubscription? _accountData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SeasonLook.changes.addListener(_refresh);
    ChatBackgrounds.changes.addListener(_refresh);
    // Messenger (Hintergrund je Chat): auf einem anderen Gerät geändert.
    _accountData = widget.client.onSync.stream
        .where(
          (s) =>
              s.accountData?.any(
                (e) => e.type == chatBackgroundsAccountDataType,
              ) ??
              false,
        )
        .listen((_) => ChatBackgrounds.notifyChanged());
    _scheduleMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _accountData?.cancel();
    ChatBackgrounds.changes.removeListener(_refresh);
    SeasonLook.changes.removeListener(_refresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      _scheduleMidnight();
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      _refresh();
      _scheduleMidnight();
    });
  }

  /// Messenger (Bewegung): Saison-Szene und Hintergrundbild blenden
  /// ineinander über, wenn der Look, die Saison oder das Bild wechselt.
  @override
  Widget build(BuildContext context) {
    final Object look;
    final Widget backdrop;
    final own = ChatBackgrounds.of(widget.client, widget.chatIds);
    if (own != null) {
      // Messenger (Hintergrund je Chat): eigener Hintergrund; die Szene
      // „gerade geltende Saison“ wechselt mit der Saison.
      final dark = Theme.of(context).brightness == Brightness.dark;
      look = (own, own.season ?? seasonFor(DateTime.now()), dark);
      backdrop = ChatBackgroundView(widget.client, own);
    } else if (SeasonLook.enabled) {
      final season = SeasonLook.seasonAt(DateTime.now());
      final dark = Theme.of(context).brightness == Brightness.dark;
      look = (season, dark);
      backdrop = SeasonSceneView(season: season, dark: dark);
    } else {
      look = widget.client.applicationAccountConfig.wallpaperUrl ?? 'none';
      backdrop = TimelineWallpaper(widget.client);
    }
    return MotionSwitcher(
      expand: true,
      scale: 1,
      duration: Motion.medium,
      child: KeyedSubtree(key: ValueKey(look), child: backdrop),
    );
  }
}

/// Der Chatbereich unter der Kopfzeile: [TimelineBackdrop] liegt hinter dem ganzen [child], also hinter Verlauf und
/// Eingabe. Die Leiste um das Eingabefeld hat selbst keinen Hintergrund; das Feld schwebt als Pille über der Szene
/// oder dem Hintergrundbild, wie bei WhatsApp. Ohne Hintergrund des Kontos und ohne Saison-Look zeichnet
/// [TimelineBackdrop] nichts, dann sieht man die Fläche der Seite wie bisher.
class TimelineBackdropArea extends StatelessWidget {
  final Client client;

  /// Einzelchats des offenen Chats, für seinen eigenen Hintergrund ([TimelineBackdrop.chatIds]).
  final List<String> chatIds;

  /// Aus, wenn statt des Verlaufs etwas anderes steht (Einladung).
  final bool enabled;
  final Widget child;

  const TimelineBackdropArea({
    required this.client,
    required this.child,
    this.enabled = true,
    this.chatIds = const [],
    super.key,
  });

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      // Messenger (Bewegung): der Hintergrund blendet ein und aus.
      Positioned.fill(
        child: MotionSwitcher(
          expand: true,
          scale: 1,
          duration: Motion.medium,
          child: enabled
              ? TimelineBackdrop(
                  client,
                  chatIds: chatIds,
                  key: const ValueKey('backdrop'),
                )
              : const SizedBox.shrink(key: ValueKey('no-backdrop')),
        ),
      ),
      child,
    ],
  );
}

/// Hintergrundbild des Kontos hinter dem Verlauf, wie im Einzelchat.
class TimelineWallpaper extends StatelessWidget {
  final Client client;

  /// Messenger (Hintergrund je Chat): ein anderes Bild als das des Kontos,
  /// mit derselben Deckkraft und Unschärfe.
  final Uri? url;

  const TimelineWallpaper(this.client, {this.url, super.key});

  static bool isSet(Client client) =>
      client.applicationAccountConfig.wallpaperUrl != null;

  @override
  Widget build(BuildContext context) {
    final config = client.applicationAccountConfig;
    final url = this.url ?? config.wallpaperUrl;
    if (url == null) return const SizedBox.shrink();
    final blur = config.wallpaperBlur ?? 0.0;
    return Opacity(
      opacity: config.wallpaperOpacity ?? 0.5,
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: MxcImage(
          cacheKey: url.toString(),
          uri: url,
          fit: BoxFit.cover,
          height: MediaQuery.sizeOf(context).height,
          width: MediaQuery.sizeOf(context).width,
          isThumbnail: false,
          placeholder: (_) => Container(),
        ),
      ),
    );
  }
}

/// Knopf „nach unten“ mit der Zahl ungelesener Nachrichten.
class ScrollDownButton extends StatelessWidget {
  final int unread;
  final VoidCallback onPressed;

  const ScrollDownButton({
    required this.unread,
    required this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Messenger (Bewegung): die Zahl wechselt mit Blenden.
    return Badge(
      isLabelVisible: unread > 0,
      label: MotionSwitcher(
        scale: 0.6,
        child: Text(unread > 999 ? '999+' : '$unread', key: ValueKey(unread)),
      ),
      child: FloatingActionButton.small(
        onPressed: onPressed,
        heroTag: null,
        tooltip: L10n.of(context).scrollDown,
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
        child: const Icon(Icons.arrow_downward_outlined),
      ),
    );
  }
}

/// Leiste oben im Verlauf: die erste ungelesene Nachricht liegt weiter oben
/// als das Geladene (vgl. `jumpToLastReadMessage` im Einzelchat).
class UnreadBanner extends StatelessWidget {
  final VoidCallback onJump;
  final VoidCallback onClose;

  const UnreadBanner({required this.onJump, required this.onClose, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      elevation: 1,
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            color: theme.colorScheme.onSurfaceVariant,
            tooltip: L10n.of(context).close,
            onPressed: onClose,
          ),
          Expanded(
            child: Text(
              L10n.of(context).unreadMessagesAbove,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(onPressed: onJump, child: Text(L10n.of(context).jump)),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// Knopf unten im Verlauf nach einem Sprung: neuere Nachrichten laden.
class LoadNewerButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onPressed;

  const LoadNewerButton({
    required this.loading,
    required this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: TextButton.icon(
        onPressed: loading ? null : onPressed,
        // Messenger (Bewegung): Pfeil und Kreisel blenden ineinander über.
        icon: MotionSwitcher(
          child: loading
              ? const SizedBox.square(
                  key: ValueKey('loading'),
                  dimension: 16,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                )
              : const Icon(
                  Icons.arrow_downward_outlined,
                  key: ValueKey('arrow'),
                ),
        ),
        label: Text(L10n.of(context).loadNewerMessages),
      ),
    ),
  );
}
