// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:collection/collection.dart';
import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/pages/sign_in/view_model/model/public_homeserver_data.dart';
import 'package:fluffychat/pages/sign_in/view_model/sign_in_state.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:flutter/widgets.dart';

class SignInViewModel extends ValueNotifier<SignInState> {
  final MatrixState matrixService;
  final bool signUp;
  final TextEditingController filterTextController = TextEditingController();

  SignInViewModel(this.matrixService, {required this.signUp})
    : super(SignInState()) {
    refreshPublicHomeservers();
    filterTextController.addListener(_filterHomeservers);
  }

  @override
  void dispose() {
    filterTextController.removeListener(_filterHomeservers);
    filterTextController.dispose();
    super.dispose();
  }

  /// Messenger: Keine Liste öffentlicher Server und kein fest eingebauter.
  /// Man gibt die Adresse seines Servers ein; sie erscheint als einziger
  /// Eintrag und ist gleich gewählt. Vorbelegt ist der Server der letzten
  /// Anmeldung (check_homeserver.dart merkt ihn sich).
  void _filterHomeservers() {
    final address = filterTextController.text.trim().toLowerCase();
    final valid =
        address.length >= 3 &&
        (address.contains('.') || address.endsWith('localhost')) &&
        Uri.tryParse(address) != null;
    final servers = valid
        ? [PublicHomeserverData(name: address)]
        : <PublicHomeserverData>[];
    value.filteredPublicHomeservers = servers;
    value.selectedHomeserver = servers.firstOrNull;
    notifyListeners();
  }

  Future<void> refreshPublicHomeservers() async {
    value.publicHomeservers = AsyncSnapshot.withData(
      ConnectionState.done,
      <PublicHomeserverData>[],
    );
    final last = AppSettings.defaultHomeserver.value;
    if (filterTextController.text.isEmpty && last.isNotEmpty) {
      filterTextController.text = last;
    }
    _filterHomeservers();
  }

  void selectHomeserver(PublicHomeserverData? publicHomeserverData) {
    value.selectedHomeserver = publicHomeserverData;
    notifyListeners();
  }

  void setLoginLoading(AsyncSnapshot<bool> loginLoading) {
    value.loginLoading = loginLoading;
    notifyListeners();
  }
}
