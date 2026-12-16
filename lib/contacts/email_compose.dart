import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/networks/networks_page.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:flutter/foundation.dart';
import 'package:matrix/matrix.dart';

/// Messenger: eine neue Mail aus den Kontakten über die Mail-Bridge
/// (matrimail). Ihr Bot legt mit `start-chat <Konto> <Adresse>` einen neuen
/// Raum an; die erste Nachricht dort wird zur Mail, ihre erste Zeile zum
/// Betreff. Das Konto wählt den Absender, wenn mehrere Postfächer angemeldet
/// sind (`compose` nähme immer das erste).

const emailBot = 'emailbot';

final _loginId = RegExp(r'email:[^\s`()<>,]+@[^\s`()<>,]+');
final _roomLink = RegExp(r'matrix\.to/#/((?:!|%21)[^\s)"<>?]+)');

/// Die Konten (Login-IDs `email:…`) aus der Antwort auf `list-logins`.
@visibleForTesting
List<String> emailLoginIds(String reply) =>
    {for (final m in _loginId.allMatches(reply)) m.group(0)!}.toList();

/// Die Raum-ID aus der Antwort auf `start-chat` („Created chat with …:
/// [Name](https://matrix.to/#/!raum:server)“), sonst null.
@visibleForTesting
String? roomIdFromReply(String reply) {
  final m = _roomLink.firstMatch(reply);
  return m == null ? null : Uri.decodeComponent(m.group(1)!);
}

/// Das Konto, das zu [userId] passt (denny.preis@… zu @denny:…), oder das
/// einzige. Null, wenn man wählen muss.
String? preferredEmailLogin(List<String> logins, String userId) {
  if (logins.length == 1) return logins.single;
  final localpart = userId.localpart?.toLowerCase() ?? '';
  final matches = [
    for (final login in logins)
      if (localpart.isNotEmpty &&
          login.substring('email:'.length).toLowerCase().startsWith(localpart))
        login,
  ];
  return matches.length == 1 ? matches.single : null;
}

/// Die bei der Mail-Bridge angemeldeten Konten.
Future<List<String>> emailLogins(Client client) async =>
    emailLoginIds(await bridgeCommandReply(client, emailBot, 'list-logins'));

const _bridgeInfoTypes = ['m.bridge', 'uk.half-shot.bridge'];

/// Ein Feld aus `channel` der Bridge-Info (`m.bridge`, sonst
/// `uk.half-shot.bridge`) von [room], wenn es mit [prefix] beginnt; ohne
/// das Präfix.
String? _bridgeChannelField(Room room, String field, String prefix) {
  for (final type in _bridgeInfoTypes) {
    for (final state in room.states[type]?.values ?? const <StrippedStateEvent>[]) {
      final channel = state.content['channel'];
      if (channel is! Map) continue;
      final value = channel[field];
      if (value is! String || !value.startsWith(prefix)) continue;
      final rest = value.substring(prefix.length).trim();
      if (rest.isNotEmpty) return rest;
    }
  }
  return null;
}

/// Messenger: das eigene Postfach, zu dem der Mail-Raum [room] gehört. Die
/// Mail-Bridge (bridgev2) schreibt das Konto als `fi.mau.receiver`
/// (`email:<Adresse>`) in die Bridge-Info. Null, wenn es dort fehlt.
String? mailboxOfRoom(Room room) =>
    _bridgeChannelField(room, 'fi.mau.receiver', 'email:');

/// Messenger: die Adresse des Gegenübers eines Mail-Raums für eine Person
/// (Portal `contact:<Adresse>` in `channel.id`); null bei Gruppen und
/// anderen Räumen.
String? mailContactOfRoom(Room room) =>
    _bridgeChannelField(room, 'id', 'contact:');

/// Die Postfächer (Adressen ohne `email:`) aus den Konten von `whoami`.
@visibleForTesting
List<String> mailboxesOfLogins(Iterable<ProvisioningLogin> logins) {
  String? mailbox(ProvisioningLogin login) => login.id.startsWith('email:')
      ? login.id.substring('email:'.length)
      : login.email ?? (login.name.contains('@') ? login.name : null);
  return {for (final login in logins) ?mailbox(login)}.toList();
}

/// Messenger: die eigenen Postfächer bei der Mail-Bridge (Adressen ohne
/// `email:`). Erst über die Provisioning-API (`whoami`), ist die nicht zu
/// erreichen, über den Bot (`list-logins`).
Future<List<String>> ownMailboxes(Client client) async {
  final api = provisioningFor(client, mailNetworkSpec);
  try {
    return mailboxesOfLogins((await api.whoami()).logins);
  } catch (e) {
    Logs().i('Mail-Bridge: Postfächer über den Bot ($e)');
  } finally {
    api.close();
  }
  return [
    for (final login in await emailLogins(client))
      login.substring('email:'.length),
  ];
}

/// Legt den Raum für eine neue Mail an [address] an und gibt seine ID zurück,
/// sobald man drin ist.
Future<String> startEmailChat(
  Client client,
  String loginId,
  String address,
) async {
  final reply = await bridgeCommandReply(
    client,
    emailBot,
    'start-chat $loginId $address',
  );
  final roomId = roomIdFromReply(reply);
  if (roomId == null) {
    throw Exception(reply.split('\n').first.trim());
  }
  Room? room() => client.getRoomById(RoomId(roomId));
  if (room() == null) {
    await client.onSync.stream
        .firstWhere((_) => room() != null)
        .timeout(const Duration(seconds: 30));
  }
  // Mit Double-Puppeting tritt man selbst bei; sonst die Einladung annehmen.
  if (room()!.membership == Membership.invite) await room()!.join();
  return roomId;
}
