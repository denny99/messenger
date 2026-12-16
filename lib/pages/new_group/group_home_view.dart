// Messenger: Auswahl, wo eine neue Gruppe lebt, und der Hinweis auf Leute,
// die das Netz nicht aufgenommen hat. Logik in group_home.dart.

import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/pages/new_group/group_home.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Erster Schritt von „Neue Gruppe“: Matrix und die verbundenen Netze.
class GroupHomeList extends StatelessWidget {
  final List<GroupHome> homes;

  /// Es werden noch Netze geprüft.
  final bool loading;
  final ValueChanged<GroupHome> onSelected;

  const GroupHomeList({
    required this.homes,
    required this.loading,
    required this.onSelected,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
          child: Text(
            'Wo soll die Gruppe leben?',
            style: theme.textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Text(
            'Eine Gruppe gibt es nur in einem Netz. Danach wählst du die '
            'Leute aus diesem Netz aus.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        for (final home in homes)
          ListTile(
            enabled: home.available,
            leading: Opacity(
              opacity: home.available ? 1 : 0.4,
              child: NetworkLogo(home.network, size: 40),
            ),
            title: Text(home.label),
            subtitle: Text(home.subtitle),
            trailing: home.available ? const Icon(Icons.chevron_right) : null,
            onTap: home.available ? () => onSelected(home) : null,
          ),
        if (loading)
          const ListTile(
            leading: SizedBox.square(
              dimension: 40,
              child: Center(child: CircularProgressIndicator.adaptive()),
            ),
            title: Text('Netze werden geprüft …'),
          ),
      ],
    );
  }
}

/// Kopf des Formulars: gewähltes Netz mit „Ändern“.
class GroupHomeHeader extends StatelessWidget {
  final GroupHome home;
  final VoidCallback? onChange;

  const GroupHomeHeader({required this.home, this.onChange, super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: NetworkLogo(home.network, size: 32),
    title: Text(
      home.isMatrix
          ? 'Gruppe in Matrix'
          : home.isMail
          ? 'Mail-Gruppe'
          : 'Gruppe in ${home.label}',
    ),
    subtitle: home.isMatrix
        ? null
        : Text(
            home.isMail
                ? mailGroupHint
                : 'Wird in ${home.label} angelegt, nur Leute von dort',
          ),
    trailing: TextButton(onPressed: onChange, child: const Text('Ändern')),
  );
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
  final send = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (context) => AlertDialog(
      title: Text(
        failed.length == 1
            ? 'Eine Person ist nicht in der Gruppe'
            : '${failed.length} Personen sind nicht in der Gruppe',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Die Gruppe ist in $network angelegt, aber ohne:'),
            const SizedBox(height: 8),
            for (final f in failed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(nameOf(f)),
                subtitle: Text(failedParticipantReason(f)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(invitable.isEmpty ? 'OK' : 'Nicht einladen'),
        ),
        if (invitable.isNotEmpty)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              invitable.length == 1
                  ? 'Einladung schicken'
                  : '${invitable.length} Einladungen schicken',
            ),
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
      SnackBar(
        content: Text('Einladung nicht gesendet: ${problems.join(', ')}'),
      ),
    );
  }
}
