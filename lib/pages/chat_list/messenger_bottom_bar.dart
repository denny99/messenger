import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/networks/app_shortcuts.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/stream_extension.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

/// Welche Seite die untere Leiste als aktiv zeigt.
enum MessengerTab { chats, contacts }

/// Untere Navigationsleiste für Handys und kleine Tablets (kein
/// Spaltenmodus). Ersetzt dort die Seitenleiste ([SpacesNavigationRail]):
/// Chats, Kontakte, Anrufe (nur wo es die Telefon-Abkürzung gibt) und
/// „Mehr“ mit allem, was in der Seitenleiste sonst keinen Platz hat.
/// Spaces stehen als Filter-Chips über der Chatliste.
class MessengerBottomBar extends StatelessWidget {
  final MessengerTab selected;

  /// Tippen auf „Chats“, wenn die Chatliste schon offen ist (z. B. den
  /// aktiven Space verlassen).
  final VoidCallback? onReselectChats;

  const MessengerBottomBar({
    required this.selected,
    this.onReselectChats,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final client = Matrix.of(context).client;
    final phone = hasPhoneShortcuts;
    final moreIndex = phone ? 3 : 2;
    return StreamBuilder(
      key: ValueKey(client.userID.toString()),
      stream: client.onSync.stream
          .where((s) => s.hasRoomUpdate)
          .rateLimit(const Duration(seconds: 1)),
      builder: (context, _) {
        // Wie das Abzeichen an „Chats“ in der Seitenleiste: ungelesene
        // Räume und Einladungen.
        final unread = client.rooms
            .where((r) => !isStickerRoom(r))
            .where((r) => r.isUnread || r.membership == Membership.invite)
            .length;
        return NavigationBar(
          selectedIndex: selected.index,
          onDestinationSelected: (i) {
            if (i == MessengerTab.chats.index) {
              if (selected == MessengerTab.chats) {
                onReselectChats?.call();
              } else {
                context.go('/rooms');
              }
            } else if (i == MessengerTab.contacts.index) {
              if (selected != MessengerTab.contacts) {
                context.go('/rooms/contacts');
              }
            } else if (i == moreIndex) {
              showMessengerMoreSheet(context);
            } else if (phone && i == 2) {
              openPhoneApp(context);
            }
          },
          destinations: [
            NavigationDestination(
              icon: Badge.count(
                count: unread,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.forum_outlined),
              ),
              selectedIcon: Badge.count(
                count: unread,
                isLabelVisible: unread > 0,
                child: const Icon(Icons.forum),
              ),
              label: L10n.of(context).chats,
            ),
            NavigationDestination(
              icon: const Icon(Icons.contacts_outlined),
              selectedIcon: const Icon(Icons.contacts),
              label: L10n.of(context).contactsTitle,
            ),
            if (phone)
              NavigationDestination(
                icon: const Icon(Icons.phone_outlined),
                label: L10n.of(context).chatListCalls,
              ),
            NavigationDestination(
              icon: const Icon(Icons.more_horiz),
              label: L10n.of(context).more,
            ),
          ],
        );
      },
    );
  }
}

/// Blatt hinter „Mehr“: die Einträge der Seitenleiste, die in der unteren
/// Leiste keinen eigenen Platz haben, plus die Einstellungen.
Future<void> showMessengerMoreSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        void run(void Function() action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasPhoneShortcuts)
                ListTile(
                  leading: const Icon(Icons.sms_outlined),
                  title: Text(L10n.of(context).messages),
                  onTap: () => run(() => openMessagesApp(context)),
                ),
              ListTile(
                leading: ClipOval(
                  child: Image.asset(
                    'assets/networks/claude.png',
                    width: 24,
                    height: 24,
                  ),
                ),
                title: const Text('Claude'),
                onTap: () => run(openClaudeApp),
              ),
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: Text(L10n.of(context).settings),
                onTap: () => run(() => context.go('/rooms/settings')),
              ),
            ],
          ),
        );
      },
    );
