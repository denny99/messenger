// Messenger: Auswahl, wo eine neue Gruppe lebt, und der Hinweis auf Leute,
// die das Netz nicht aufgenommen hat. Logik in group_home.dart.

import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/pages/new_group/group_home.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Messenger (Gruppe): Kanal der Gruppe als Auswahlfeld über dem Namen,
/// mit Logo wie die Kanalwahl am Chat. Es stehen nur Netze zur Wahl, deren
/// Bridge Gruppen anlegen kann; bei Mail darunter, wie die Gruppe arbeitet.
class GroupChannelField extends StatelessWidget {
  final List<GroupHome> homes;
  final GroupHome selected;

  /// Die Netze werden noch gefragt (weitere können dazukommen).
  final bool loading;
  final ValueChanged<GroupHome>? onChanged;

  const GroupChannelField({
    required this.homes,
    required this.selected,
    required this.loading,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final items = homes.contains(selected) ? homes : [selected, ...homes];
    final onChanged = this.onChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<GroupHome>(
          // Neu aufbauen, wenn Netze dazukommen.
          key: ValueKey(items.length),
          initialValue: selected,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l10n.newGroupChannelLabel,
            suffixIcon: loading
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          items: [
            for (final home in items)
              DropdownMenuItem(
                value: home,
                child: Row(
                  children: [
                    NetworkLogo(home.network, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        home.displayName(l10n),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: onChanged == null
              ? null
              : (home) {
                  if (home != null) onChanged(home);
                },
        ),
        // Der Hinweis zu Mail-Gruppen klappt auf und zu.
        MotionReveal(
          child: !selected.isMail
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Text(
                    l10n.newGroupMailHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Zeigt, wer nicht in die Gruppe kam, und bietet die Einladung per
/// Nachricht an, wo das Netz sie kann (WhatsApp bei Privatsphäre-Sperre).
/// Die Einladung geht erst auf Tipp in den Einzelchat.
Future<void> showFailedParticipantsDialog(
  BuildContext context, {
  required Client client,
  required String network,
  required List<FailedGroupParticipant> failed,
  required Map<String, String> names,
}) async {
  final l10n = L10n.of(context);
  String nameOf(FailedGroupParticipant f) => failedParticipantName(
    f,
    names: names,
    roomName: (id) => client.getRoomById(RoomId(id))?.getLocalizedDisplayname(),
  );
  final invitable = failed
      .where(
        (f) => f.canInvite && client.getRoomById(RoomId(f.dmRoomId!)) != null,
      )
      .toList();
  final send = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      title: Text(l10n.newGroupFailedTitle(failed.length)),
      scrollable: true,
      onSubmit: () => Navigator.of(context).pop(invitable.isNotEmpty),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.newGroupCreatedWithout(network)),
          const SizedBox(height: 8),
          for (final f in failed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(nameOf(f)),
              subtitle: Text(failedParticipantReason(l10n, f)),
            ),
        ],
      ),
      actions: [
        AdaptiveDialogAction(
          isDefaultAction: invitable.isEmpty,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            invitable.isEmpty ? l10n.newGroupFailedOk : l10n.newGroupDontInvite,
          ),
        ),
        if (invitable.isNotEmpty)
          AdaptiveDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.newGroupSendInvites(invitable.length)),
          ),
      ],
    ),
  );
  if (send != true) return;
  final problems = <String>[];
  for (final f in invitable) {
    try {
      await client
          .getRoomById(RoomId(f.dmRoomId!))!
          .sendEvent(f.inviteContent!, type: f.inviteEventType);
    } catch (e, s) {
      Logs().w('Gruppen-Einladung an ${f.userId} nicht gesendet', e, s);
      problems.add(nameOf(f));
    }
  }
  if (problems.isNotEmpty && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.newGroupInviteNotSent(problems.join(', ')))),
    );
  }
}
