// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/bootstrap/view_model/bootstrap_view_model.dart';
import 'package:fluffychat/pages/bootstrap/widgets/new_passphrase_view.dart';
import 'package:fluffychat/pages/bootstrap/widgets/restore_bootstrap_view.dart';
import 'package:fluffychat/pages/bootstrap/widgets/store_recovery_key_view.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/layouts/login_scaffold.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:fluffychat/widgets/view_model_builder.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class BootstrapPage extends StatelessWidget {
  final bool reset;
  const BootstrapPage({required this.reset, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ViewModelBuilder(
      create: () =>
          BootstrapViewModel(client: Matrix.of(context).client, reset: reset),
      builder: (context, viewModel, _) {
        final cryptoIdentityState = viewModel.value.cryptoIdentityState;
        if (cryptoIdentityState?.connected == true && !reset) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => viewModel.goToRoomsPageAfterSuccess(context),
          );
        }

        final title = cryptoIdentityState == null
            ? L10n.of(context).loadingPleaseWait
            : cryptoIdentityState.initialized && !viewModel.value.reset
            ? L10n.of(context).restoreCryptoIdentity
            : viewModel.value.reset
            ? viewModel.value.recoveryKey != null
                  ? L10n.of(context).youAreReadyToStart
                  : L10n.of(context).resetCryptoIdentity
            : L10n.of(context).setUpCryptoIdentity;

        return LoginScaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: viewModel.value.recoveryKey != null
                ? null
                : CloseButton(
                    onPressed: () async {
                      if (!reset) {
                        final consent = await showOkCancelAlertDialog(
                          context: context,
                          title: L10n.of(context).skipChatBackup,
                          message: L10n.of(context).skipChatBackupWarning,
                          okLabel: L10n.of(context).skip,
                          isDestructive: true,
                        );
                        if (consent != OkCancelResult.ok) return;
                        if (!context.mounted) return;
                      }
                      context.go('/rooms');
                    },
                  ),
            // Messenger: Titel, Weiter-Knopf und Schritte wechseln mit
            // Blenden statt zu springen.
            title: MotionFade(
              alignment: AlignmentDirectional.centerStart,
              child: Text(title, key: ValueKey(title)),
            ),
            actions: [
              MotionPop(
                visible: viewModel.value.recoveryKey != null,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: () => context.go('/rooms'),
                    child: Text(L10n.of(context).continueText),
                  ),
                ),
              ),
            ],
          ),

          // Der alte Schritt geht sofort: Eingabefelder und Scroll-Controller
          // gehören dem ViewModel und dürfen nicht zweimal im Baum stehen.
          body: MotionFade(
            crossFade: false,
            animateSize: false,
            child: cryptoIdentityState == null
                ? const Center(
                    key: ValueKey('loading'),
                    child: CircularProgressIndicator.adaptive(),
                  )
                : !cryptoIdentityState.initialized || viewModel.value.reset
                ? viewModel.value.recoveryKey == null
                      ? NewPassphraseView(
                          viewModel,
                          key: const ValueKey('new-passphrase'),
                        )
                      : StoreRecoveryKeyView(
                          viewModel,
                          key: const ValueKey('store-key'),
                        )
                : RestoreBootstrapView(
                    viewModel,
                    key: const ValueKey('restore'),
                  ),
          ),
        );
      },
    );
  }
}
