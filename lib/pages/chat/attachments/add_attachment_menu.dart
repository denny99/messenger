import 'package:file_picker/file_picker.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/send_location_dialog.dart';
import 'package:fluffychat/pages/chat/start_poll_bottom_sheet.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/utils/file_selector.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

enum AddPopupMenuActions {
  image,
  video,
  // Messenger (Eingabe): Fotos und Videos in einer Auswahl, für das Fenster
  // „Anhängen“ (attach_panel.dart).
  media,
  file,
  poll,
  photoCamera,
  videoCamera,
  location,
}

/// Die Einträge des ⊕-Menüs (Messenger: auch für das kombinierte Menü mit
/// der Kanalwahl auf schmalen Bildschirmen).
List<PopupMenuEntry<AddPopupMenuActions>> addAttachmentMenuItems(
  BuildContext context,
) {
  final theme = Theme.of(context);
  final l10n = L10n.of(context);

  PopupMenuItem<AddPopupMenuActions> item(
    AddPopupMenuActions value,
    IconData icon,
    String label,
  ) => PopupMenuItem(
    value: value,
    child: ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.onPrimaryContainer,
        foregroundColor: theme.colorScheme.primaryContainer,
        child: Icon(icon),
      ),
      title: Text(label),
      contentPadding: const EdgeInsets.all(0),
    ),
  );

  return [
    if (PlatformInfos.isMobile)
      item(
        AddPopupMenuActions.location,
        Icons.gps_fixed_outlined,
        l10n.shareLocation,
      ),
    item(AddPopupMenuActions.poll, Icons.poll_outlined, l10n.startPoll),
    PopupMenuDivider(),
    if (PlatformInfos.isMobile) ...[
      item(
        AddPopupMenuActions.videoCamera,
        Icons.videocam_outlined,
        l10n.recordAVideo,
      ),
      item(
        AddPopupMenuActions.photoCamera,
        Icons.camera_alt_outlined,
        l10n.takeAPhoto,
      ),
      PopupMenuDivider(),
    ],
    item(AddPopupMenuActions.video, Icons.movie_outlined, l10n.sendVideo),
    item(AddPopupMenuActions.image, Icons.image_outlined, l10n.sendImage),
    item(AddPopupMenuActions.file, Icons.attachment_outlined, l10n.sendFile),
  ];
}

/// The ⊕ next to the input, shared by the normal chat and the person chat:
/// location (mobile only), poll, camera and video camera (mobile only),
/// video, image and file.
class AddAttachmentMenuButton extends StatelessWidget {
  final ValueChanged<AddPopupMenuActions> onSelected;

  const AddAttachmentMenuButton({required this.onSelected, super.key});

  @override
  Widget build(BuildContext context) => PopupMenuButton<AddPopupMenuActions>(
    useRootNavigator: true,
    icon: const Icon(Icons.add_circle_outline),
    iconColor: Theme.of(context).colorScheme.onPrimaryContainer,
    onSelected: onSelected,
    itemBuilder: addAttachmentMenuItems,
  );
}

/// Runs [action] of the ⊕ menu for [room]. Poll and location act at once and
/// return nothing; the others return the picked or recorded files for the
/// attachment tray.
Future<List<XFile>> runAddPopupMenuAction(
  BuildContext context,
  Room room,
  AddPopupMenuActions action,
) async {
  // Warms the cached upload limit for the send that follows.
  room.client.getConfig();

  switch (action) {
    case AddPopupMenuActions.file:
      return selectFiles(context, allowMultiple: true);
    case AddPopupMenuActions.image:
      return selectFiles(context, allowMultiple: true, type: FileType.image);
    case AddPopupMenuActions.video:
      return selectFiles(context, allowMultiple: true, type: FileType.video);
    case AddPopupMenuActions.media:
      return selectFiles(context, allowMultiple: true, type: FileType.media);
    case AddPopupMenuActions.poll:
      await showAdaptiveBottomSheet(
        context: context,
        builder: (context) => StartPollBottomSheet(room: room),
      );
      return const [];
    case AddPopupMenuActions.photoCamera:
      final file = await ImagePicker().pickImage(source: ImageSource.camera);
      return [?file];
    case AddPopupMenuActions.videoCamera:
      final file = await ImagePicker().pickVideo(
        source: ImageSource.camera,
        maxDuration: const Duration(minutes: 1),
      );
      return [?file];
    case AddPopupMenuActions.location:
      await showAppDialog(
        context: context,
        builder: (c) => SendLocationDialog(room: room),
      );
      return const [];
  }
}
