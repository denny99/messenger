// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/settings_3pid/settings_3pid.dart';
import 'package:fluffychat/widgets/layouts/max_width_body.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class Settings3PidView extends StatelessWidget {
  final Settings3PidController controller;

  const Settings3PidView(this.controller, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    controller.request ??= Matrix.of(context).client.getAccount3PIDs();
    return Scaffold(
      appBar: AppBar(
        leading: const Center(child: BackButton()),
        title: Text(L10n.of(context).passwordRecovery),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_outlined),
            onPressed: controller.add3PidAction,
            tooltip: L10n.of(context).addEmail,
          ),
        ],
      ),
      body: MaxWidthBody(
        withScrolling: false,
        child: FutureBuilder<List<ThirdPartyIdentifier>?>(
          future: controller.request,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<ThirdPartyIdentifier>?> snapshot,
              ) {
                // Messenger: Kreisel, Fehler und Liste blenden ineinander
                // über (gleicher Typ an gleicher Stelle, Key je Zustand).
                if (snapshot.hasError) {
                  return MotionFade(
                    animateSize: false,
                    child: Center(
                      key: const ValueKey('error'),
                      child: Text(
                        snapshot.error.toString(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const MotionFade(
                    animateSize: false,
                    child: Center(
                      key: ValueKey('loading'),
                      child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                    ),
                  );
                }
                final identifier = snapshot.data!;
                return MotionFade(
                  animateSize: false,
                  child: Column(
                    key: const ValueKey('list'),
                    children: [
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.scaffoldBackgroundColor,
                          foregroundColor: identifier.isEmpty
                              ? theme.appColors.warning
                              : theme.colorScheme.onSurfaceVariant,
                          child: Icon(
                            identifier.isEmpty
                                ? Icons.warning_outlined
                                : Icons.info_outlined,
                          ),
                        ),
                        title: Text(
                          identifier.isEmpty
                              ? L10n.of(context).noPasswordRecoveryDescription
                              : L10n.of(
                                  context,
                                ).withTheseAddressesRecoveryDescription,
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: ListView.builder(
                          itemCount: identifier.length,
                          itemBuilder: (BuildContext context, int i) =>
                              ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      theme.scaffoldBackgroundColor,
                                  foregroundColor:
                                      theme.colorScheme.onSurfaceVariant,
                                  child: Icon(identifier[i].iconData),
                                ),
                                title: Text(identifier[i].address),
                                trailing: IconButton(
                                  tooltip: L10n.of(context).delete,
                                  icon: const Icon(
                                    Icons.delete_forever_outlined,
                                  ),
                                  color: theme.colorScheme.error,
                                  onPressed: () =>
                                      controller.delete3Pid(identifier[i]),
                                ),
                              ),
                        ),
                      ),
                    ],
                  ),
                );
              },
        ),
      ),
    );
  }
}

extension on ThirdPartyIdentifier {
  IconData get iconData {
    switch (medium) {
      case ThirdPartyIdentifierMedium.email:
        return Icons.mail_outline_rounded;
      case ThirdPartyIdentifierMedium.msisdn:
        return Icons.phone_android_outlined;
    }
  }
}
