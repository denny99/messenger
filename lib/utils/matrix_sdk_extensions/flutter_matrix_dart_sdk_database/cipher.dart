// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:math';

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/client_manager.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:matrix/matrix.dart';

import 'database_key.dart';

const _passwordStorageKey = 'database_password';

const iosOptions = IOSOptions(
  groupId: 'group.com.deltastone.chat-dev',
  accessibility: .first_unlock,
);

// Messenger: Ein Fehler beim Lesen oder Schreiben des Schlüsselbunds löscht
// nie den Schlüssel (FluffyChat hat ihn hier gelöscht und danach die
// Datenbank verworfen). Was wann neu angelegt wird, steht in
// [decideDatabaseKeyAction]. [fileState] sagt, was an der Stelle der
// Datenbank schon liegt.
//
// Wirft [DatabaseKeyUnavailableException], wenn es Daten gibt, die ohne den
// Schlüssel nicht zu öffnen sind.
Future<({String? cipher, DatabaseKeyStatus status})> getDatabaseKey(
  DatabaseFileState fileState,
) async {
  if (!PlatformInfos.canUseSecureStorage) {
    return _withoutKey(
      DatabaseKeyStatus.unsupported,
      fileState,
      'Run `snap connect fluffychat:password-manager-service` to enable it.',
    );
  }

  String? password;
  DatabaseKeyStatus status;
  Object? readError;
  try {
    password = await readWithRetry(
      _readStoredKey,
      retryIf: (e) => e is! MissingPluginException,
    );
    status = password == null
        ? DatabaseKeyStatus.missing
        : DatabaseKeyStatus.found;
  } on MissingPluginException catch (e) {
    status = DatabaseKeyStatus.unsupported;
    readError = e;
  } catch (e, s) {
    Logs().w('Unable to read the database key', e, s);
    status = DatabaseKeyStatus.error;
    readError = e;
  }

  switch (decideDatabaseKeyAction(keyStatus: status, fileState: fileState)) {
    case DatabaseKeyAction.useKey:
      return (cipher: password, status: status);
    case DatabaseKeyAction.createKey:
      return _createKey(fileState);
    case DatabaseKeyAction.unencrypted:
      return _withoutKey(status, fileState, readError ?? status.name);
    case DatabaseKeyAction.fail:
      Logs().e(
        'Database key not available ($status) but an encrypted database '
        'exists. Keep everything and stop.',
        readError,
      );
      throw DatabaseKeyUnavailableException(status, readError);
  }
}

/// Liest den gespeicherten Schlüssel; `null` heißt: keiner gespeichert.
Future<String?> _readStoredKey() async {
  final password = await FlutterSecureStorage(
    iOptions: iosOptions,
  ).read(key: _passwordStorageKey, iOptions: iosOptions);
  if (password != null || !PlatformInfos.isIOS) return password;

  final legacyPassword = await FlutterSecureStorage().read(
    key: _passwordStorageKey,
  );
  if (legacyPassword == null) return null;
  Logs().i('Migrate database key location on iOS...');
  // Messenger: erst an den neuen Ort schreiben, dann den alten löschen –
  // sonst ist der Schlüssel weg, wenn das Schreiben fehlschlägt.
  try {
    await FlutterSecureStorage(iOptions: iosOptions).write(
      key: _passwordStorageKey,
      value: legacyPassword,
      iOptions: iosOptions,
    );
    await FlutterSecureStorage().delete(key: _passwordStorageKey);
  } catch (e, s) {
    Logs().w('Unable to migrate database key location on iOS', e, s);
  }
  return legacyPassword;
}

/// Legt einen neuen Schlüssel an. Nur für [DatabaseFileState.none] und
/// [DatabaseFileState.plain]: Geht das Schreiben schief, geht es ohne
/// Verschlüsselung weiter, ohne etwas zu löschen.
Future<({String? cipher, DatabaseKeyStatus status})> _createKey(
  DatabaseFileState fileState,
) async {
  try {
    final rng = Random.secure();
    final list = Uint8List(32);
    list.setAll(0, Iterable.generate(list.length, (i) => rng.nextInt(256)));
    final newPassword = base64UrlEncode(list);
    await FlutterSecureStorage(
      iOptions: iosOptions,
    ).write(key: _passwordStorageKey, value: newPassword, iOptions: iosOptions);
    // workaround for if we just wrote to the key and it still doesn't exist
    final password = await FlutterSecureStorage(
      iOptions: iosOptions,
    ).read(key: _passwordStorageKey, iOptions: iosOptions);
    if (password == null) throw MissingPluginException();
    return (cipher: password, status: DatabaseKeyStatus.found);
  } on MissingPluginException catch (e) {
    return _withoutKey(DatabaseKeyStatus.unsupported, fileState, e);
  } catch (e, s) {
    Logs().w('Unable to create the database key', e, s);
    return _withoutKey(DatabaseKeyStatus.error, fileState, e);
  }
}

({String? cipher, DatabaseKeyStatus status}) _withoutKey(
  DatabaseKeyStatus status,
  DatabaseFileState fileState,
  Object reason,
) {
  // Eine verschlüsselte Datenbank lässt sich ohne Schlüssel nicht öffnen.
  if (fileState == DatabaseFileState.encrypted) {
    throw DatabaseKeyUnavailableException(status, reason);
  }
  Logs().w('Database encryption disabled ($status)', reason);
  _sendNoEncryptionWarning(reason);
  return (cipher: null, status: status);
}

Future<void> _sendNoEncryptionWarning(Object exception) async {
  final isStored = AppSettings.noEncryptionWarningShown.value;

  if (isStored == true) return;

  final l10n = await lookupL10n(PlatformDispatcher.instance.locale);
  ClientManager.sendInitNotification(
    l10n.noDatabaseEncryption,
    exception.toString(),
  );

  await AppSettings.noEncryptionWarningShown.setItem(true);
}
