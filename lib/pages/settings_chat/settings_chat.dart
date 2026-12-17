// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:fluffychat/utils/localized_exception_extension.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/toast.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'settings_chat_view.dart';

class SettingsChat extends StatefulWidget {
  const SettingsChat({super.key});

  @override
  SettingsChatController createState() => SettingsChatController();
}

class SettingsChatController extends State<SettingsChat> {
  void updateState() => setState(() {});

  /// Messenger (Effekte): spielt die Vorschau im Abschnitt „Effekte“.
  final effects = SendEffectController();

  @override
  void dispose() {
    effects.dispose();
    super.dispose();
  }

  /// Messenger (Mail): ob die Mail-Bridge gelesene Mails in den Papierkorb
  /// des Postfachs legt (sonst nur als gelesen markiert). Null, solange
  /// unbekannt oder ohne nutzbare Mail-Bridge; dann fehlt der Schalter.
  bool? trashReadMails;
  bool _savingTrashReadMails = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMailSettings());
  }

  /// Einmal beim Öffnen: die Einstellung der Mail-Bridge.
  Future<void> _loadMailSettings() async {
    if (!mounted) return;
    final api = provisioningFor(Matrix.of(context).client, mailNetworkSpec);
    try {
      final settings = await usableMailUserSettings(api);
      if (mounted && settings != null) {
        setState(() => trashReadMails = settings.trashOnRead);
      }
    } finally {
      api.close();
    }
  }

  /// Schalter umgelegt: gleich anzeigen, bei der Bridge speichern, bei einem
  /// Fehler zurück und Hinweis.
  Future<void> setTrashReadMails(bool value) async {
    final previous = trashReadMails;
    if (previous == null || _savingTrashReadMails) return;
    _savingTrashReadMails = true;
    setState(() => trashReadMails = value);
    final api = provisioningFor(Matrix.of(context).client, mailNetworkSpec);
    try {
      final saved = await api.setMailUserSettings(trashOnRead: value);
      if (mounted) setState(() => trashReadMails = saved.trashOnRead);
    } catch (e, s) {
      Logs().w('Mail-Bridge: Papierkorb-Einstellung nicht gespeichert', e, s);
      if (mounted) {
        setState(() => trashReadMails = previous);
        showToast(context, e.toLocalizedString(context), error: true);
      }
    } finally {
      api.close();
      _savingTrashReadMails = false;
    }
  }

  @override
  Widget build(BuildContext context) => SettingsChatView(this);
}
