// Messenger: selbstlöschende Nachrichten – Auswahl im Chat-Menü und Hinweis im
// Chatkopf. Die Logik steht in disappearing_timer.dart.

import 'dart:async';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/future_loading_dialog.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'disappearing_timer.dart';

/// Die Fähigkeit des Raums, wenn die App den Timer dort umstellen darf.
DisappearingCapability? editableDisappearingCapability(Room room) {
  if (room.membership != Membership.join) return null;
  if (!room.canChangeStateEvent(disappearingTimerStateType)) return null;
  return disappearingCapabilityOf(room);
}

/// Auswahl Aus / 24 Stunden / 7 Tage / 90 Tage für alle [rooms] einer Person,
/// in denen die Bridge das kann; Rückfrage mit jedem Netz, dann der Zustand
/// `com.beeper.disappearing_timer` je Raum. Die Bridge stellt den Chat im Netz
/// um.
Future<void> showDisappearingTimerDialog(
  BuildContext context,
  List<Room> rooms,
) async {
  await Future.wait(rooms.map((r) => r.postLoad()));
  final targets = <(Room, DisappearingCapability)>[
    for (final room in rooms)
      if (editableDisappearingCapability(room) case final cap?) (room, cap),
  ];
  if (targets.isEmpty || !context.mounted) return;
  final presets = commonDisappearingPresets([for (final t in targets) t.$2]);
  if (presets.isEmpty) return;
  final current = commonDisappearingTimer([
    for (final t in targets) disappearingTimerOf(t.$1),
  ]);
  var selected = disappearingPreselection(
    presets,
    current: current == Duration.zero ? null : current,
    standard: DisappearingPreset.ofDays(
      AppSettings.disappearingTimerDefaultDays.value,
    ),
  );
  final currentPreset = current == null
      ? null
      : DisappearingPreset.ofDuration(current) ?? DisappearingPreset.off;
  final l10n = L10n.of(context);
  final choice = await showAppDialog<DisappearingPreset>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AppDialog(
        title: Text(l10n.disappearingTitle),
        scrollable: true,
        onSubmit: () => Navigator.of(context).pop(selected),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (targets.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${l10n.disappearingAppliesTo(joinAndList(l10n, [for (final t in targets) _networkOf(l10n, t.$1)]))}'
                  '${current == null ? ' ${l10n.disappearingMixed}' : ''}',
                ),
              ),
            RadioGroup<DisappearingPreset>(
              groupValue: selected,
              onChanged: (p) => setState(() => selected = p ?? selected),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final p in presets)
                    RadioListTile<DisappearingPreset>.adaptive(
                      value: p,
                      title: Text(p.label(l10n)),
                      subtitle: p == currentPreset
                          ? Text(l10n.disappearingCurrent)
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          AdaptiveDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          AdaptiveDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(selected),
            child: Text(l10n.disappearingApply),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  final changing = [
    for (final t in targets)
      if ((disappearingTimerOf(t.$1) ?? Duration.zero) != choice.duration) t,
  ];
  if (changing.isEmpty) return;

  final first = changing.first.$1;
  final confirmed = await showOkCancelAlertDialog(
    context: context,
    title: choice == DisappearingPreset.off
        ? l10n.disappearingTurnOffTitle
        : l10n.disappearingTurnOnTitle,
    message: disappearingConfirmText(
      l10n,
      name: first.getLocalizedDisplayname(MatrixLocals(l10n)),
      network: joinAndList(l10n, [
        for (final t in changing) _networkOf(l10n, t.$1),
      ]),
      isDirect: changing.every((t) => t.$2.isDirect),
      choice: choice,
    ),
    okLabel: choice == DisappearingPreset.off
        ? l10n.disappearingTurnOff
        : l10n.disappearingTurnOn,
    cancelLabel: l10n.cancel,
  );
  if (confirmed != OkCancelResult.ok || !context.mounted) return;
  await showFutureLoadingDialog(
    context: context,
    future: () => Future.wait([
      for (final (room, cap) in changing)
        room.client.setRoomStateWithKey(
          room.id,
          disappearingTimerStateType,
          '',
          buildDisappearingTimerContent(cap, choice.duration),
        ),
    ]),
  );
}

String _networkOf(L10n l10n, Room room) =>
    ContactChat.fromRoom(room)?.network.displayName(l10n) ??
    l10n.disappearingNetworkFallback;

/// Kleiner Hinweis „⏱ 90 T“, solange im Raum ein Timer läuft.
class DisappearingTimerHint extends StatefulWidget {
  final Room room;
  final double size;

  const DisappearingTimerHint(this.room, {this.size = 11, super.key});

  @override
  State<DisappearingTimerHint> createState() => _DisappearingTimerHintState();
}

class _DisappearingTimerHintState extends State<DisappearingTimerHint> {
  StreamSubscription<SyncUpdate>? _sub;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(DisappearingTimerHint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room != widget.room) {
      _sub?.cancel();
      _listen();
    }
  }

  void _listen() {
    final roomId = widget.room.id;
    _sub = widget.room.client.onSync.stream
        .where((sync) => sync.rooms?.join?.containsKey(roomId) ?? false)
        .listen((_) {
          if (mounted) setState(() {});
        });
    // Der Zustand ist nicht „wichtig“ und liegt erst nach postLoad im Speicher.
    if (widget.room.partial) {
      widget.room.postLoad().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /// Messenger (Bewegung): der Hinweis schiebt sich auf und zu, ein neuer
  /// Wert blendet über.
  @override
  Widget build(BuildContext context) {
    final timer = disappearingTimerOf(widget.room);
    return MotionReveal(
      axis: Axis.horizontal,
      alignment: Alignment.centerLeft,
      child: timer == null ? null : _hint(context, timer),
    );
  }

  Widget _hint(BuildContext context, Duration timer) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    final l10n = L10n.of(context);
    final label = disappearingShortLabel(l10n, timer);
    return Tooltip(
      message: disappearingTooltip(l10n, timer),
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined, size: widget.size + 2, color: color),
            const SizedBox(width: 2),
            MotionSwitcher(
              scale: 0.8,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                key: ValueKey(label),
                style: TextStyle(fontSize: widget.size, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
