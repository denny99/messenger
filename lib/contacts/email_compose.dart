import 'package:fluffychat/networks/networks_page.dart';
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
