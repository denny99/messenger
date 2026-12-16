// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class FileSendStatusIndicator extends StatelessWidget {
  final FileSendingStatus fileSendingStatus;
  const FileSendStatusIndicator({super.key, required this.fileSendingStatus});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Messenger (Bewegung): die Schritte (verkleinern, verschlüsseln,
          // hochladen) wechseln mit Blenden.
          MotionSwitcher(
            child: Icon(
              switch (fileSendingStatus) {
                FileSendingStatus.generatingThumbnail =>
                  Icons.compress_outlined,
                FileSendingStatus.encrypting => Icons.lock_outlined,
                FileSendingStatus.uploading => Icons.upload_outlined,
              },
              key: ValueKey(fileSendingStatus),
              size: 18,
            ),
          ),
          const CircularProgressIndicator(strokeWidth: 3),
        ],
      ),
    );
  }
}
