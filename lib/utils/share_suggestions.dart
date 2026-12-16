import 'dart:async';
import 'dart:typed_data';

import 'package:fluffychat/networks/room_display_name.dart';
import 'package:fluffychat/person_chat/person_chats.dart';
import 'package:fluffychat/stickers/default_sticker_packs.dart';
import 'package:fluffychat/utils/apns_push.dart';
import 'package:fluffychat/utils/notifications/notification_avatar_extension.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/utils/siri_persons.dart';
import 'package:matrix/matrix.dart';

/// Messenger: Personen und Gruppen der App in der oberen Reihe des
/// Teilen-Fensters von iOS (wie Nachrichten oder WhatsApp).
///
/// iOS schlägt dort Unterhaltungen vor, für die die App `INSendMessageIntent`
/// gespendet hat. Die App spendet jede Nachricht, die sie selbst sendet
/// ([ShareSuggestions.watch]); die Notification Service Extension spendet die
/// eingehenden. Beide nehmen dieselbe Kennung ([conversationIdentifierOf],
/// `SiriConversations.conversationIdentifier` in Swift): eine Person der App
/// ist `person:<Schlüssel>` (ein Vorschlag, egal über welches Netz), eine
/// Gruppe oder ein Raum ohne Person die Raum-ID.
///
/// Tippt man einen Vorschlag an, merkt sich die Share Extension die Kennung
/// (ios/FluffyChat Share/ShareViewController.swift) und springt gleich in die
/// App; [takeSharedConversationRoute] macht daraus den Chat, in den das
/// Geteilte geht.

/// Höchstens so viele Mitglieder einer Gruppe gehen mit der Spende.
const shareSuggestionMaxRecipients = 10;

/// Dieselbe Unterhaltung wird höchstens so oft gespendet (zehn Fotos auf
/// einmal sind eine Unterhaltung, nicht zehn).
const shareSuggestionMinInterval = Duration(minutes: 1);

/// Kennung der Unterhaltung: `person:<Schlüssel>` für einen Personen-Chat,
/// sonst die Raum-ID.
String conversationIdentifierOf(PersonChat? chat, String roomId) =>
    chat != null && !chat.isRoomOnly ? '$siriPersonPrefix${chat.key}' : roomId;

/// Was die App für einen Raum spendet.
class ShareSuggestion {
  /// `person:<Schlüssel>` oder die Raum-ID.
  final String conversation;
  final String name;
  final bool isGroup;

  /// Kennung und Name je Empfänger: die Person selbst, bei Gruppen die
  /// bekannten Mitglieder.
  final List<({String id, String name})> recipients;
  final String roomId;

  /// Geist des Gegenübers im Einzelchat, sonst null.
  final String? directUserId;

  /// Bild aus dem Adressbuch; hat Vorrang vor [avatarUrl].
  final Uint8List? thumbnail;
  final Uri? avatarUrl;

  const ShareSuggestion({
    required this.conversation,
    required this.name,
    required this.isGroup,
    required this.recipients,
    required this.roomId,
    this.directUserId,
    this.thumbnail,
    this.avatarUrl,
  });

  /// Argumente für `donateConversation` (SiriConversations.Donation in Swift).
  Map<String, Object?> toChannel({
    required String clientName,
    required String eventId,
    Uint8List? image,
  }) => {
    'conversation': conversation,
    'name': name,
    'group': isGroup,
    'recipients': [
      for (final r in recipients) {'id': r.id, 'name': r.name},
    ],
    'client': clientName,
    'room': roomId,
    'event': eventId,
    'user': ?directUserId,
    'image': ?image,
  };
}

/// Die Spende für [room]; null für Räume, die kein Vorschlag sein sollen
/// (Spaces, Bot-Chats der Bridges, der Sticker-Raum, nicht beigetreten) und
/// solange der Index der Personen-Chats nicht fertig ist (sonst würde ein
/// Einzelchat als Raum gespendet).
ShareSuggestion? shareSuggestionOf(Room room, PersonChatIndex index) {
  if (!index.ready ||
      room.membership != Membership.join ||
      room.isSpace ||
      isStickerRoom(room) ||
      isBridgeBotChat(room)) {
    return null;
  }
  final chat = index.byRoomId[room.id];
  final person = chat?.person;
  if (chat != null && person != null) {
    final conversation = conversationIdentifierOf(chat, room.id);
    return ShareSuggestion(
      conversation: conversation,
      name: chat.name,
      isGroup: false,
      recipients: [(id: conversation, name: chat.name)],
      roomId: room.id,
      directUserId: chat.chatOf(room.id)?.userId,
      thumbnail: person.thumbnail,
      avatarUrl: person.avatarUrl,
    );
  }
  final me = room.client.userID;
  final members = <({String id, String name})>[
    for (final id in room.summary.mHeroes ?? const <String>[])
      if (id.isNotEmpty && id != me && !isBridgeBot(id))
        (
          id: id,
          // Nur der bekannte Stand, ohne Profil-Abfrage beim Server.
          name:
              room
                  .getState(EventTypes.RoomMember, id)
                  ?.asUser(room)
                  .calcDisplayname() ??
              id.localpart ??
              id,
        ),
  ];
  return ShareSuggestion(
    conversation: room.id,
    name: room.getDisplayNameWithoutBots(),
    isGroup: true,
    recipients: members.take(shareSuggestionMaxRecipients).toList(),
    roomId: room.id,
    avatarUrl: room.avatar,
  );
}

/// Eine Nachricht, die dieses Gerät eben gesendet hat (das SDK meldet sie
/// einmal mit Status `sent`; dieselbe Nachricht aus dem Sync ist `synced`).
bool isOwnSentMessage(Event event, String? me) =>
    me != null &&
    event.senderId == me &&
    event.status == EventStatus.sent &&
    (event.type == EventTypes.Message || event.type == EventTypes.Sticker);

/// Man hat den Raum verlassen oder wurde entfernt.
bool isOwnLeave(Event event, String? me) =>
    me != null &&
    event.type == EventTypes.RoomMember &&
    event.stateKey == me &&
    const {'leave', 'ban'}.contains(event.content.tryGet<String>('membership'));

/// Die Kennungen, deren Spenden nach dem Verlassen von [roomId] weg sollen:
/// der Raum und, wenn die Person keinen anderen Chat mehr hat, die Person.
List<String> conversationsOfLeftRoom(String roomId, PersonChatIndex index) {
  final chat = index.byRoomId[roomId];
  return [
    roomId,
    if (chat != null &&
        !chat.isRoomOnly &&
        chat.rooms.every(
          (r) => r.id == roomId || r.membership != Membership.join,
        ))
      conversationIdentifierOf(chat, roomId),
  ];
}

/// Route zum Chat der Unterhaltung [conversation] mit dem Konto, in dem sie
/// liegt; null, wenn keins sie kennt (dann wählt man im Teilen-Dialog).
/// Bei einer Person wählt die App den Kanal wie der Personen-Chat
/// ([siriPersonRoom]).
///
/// [indexOf] gibt den Index je Konto vor (Tests).
String? sharedConversationRoute(
  Iterable<Client> clients,
  String conversation, {
  PersonChatIndex? Function(Client client)? indexOf,
}) {
  for (final client in clients) {
    final Room? room;
    if (conversation.startsWith(siriPersonPrefix)) {
      room = siriPersonRoom(
        client,
        conversation.substring(siriPersonPrefix.length),
        index: indexOf?.call(client),
      );
    } else {
      room = client.getRoomById(RoomId(conversation));
    }
    if (room == null ||
        room.membership != Membership.join ||
        !room.canSendDefaultMessages) {
      continue;
    }
    return Uri(
      path: '/rooms/${room.id}',
      queryParameters: {'client': client.clientName},
    ).toString();
  }
  return null;
}

/// Die Route zum Vorschlag, über den eben geteilt wurde (nur iPhone, nur
/// einmal); null beim Teilen ohne Vorschlag.
Future<String?> takeSharedConversationRoute(Iterable<Client> clients) async {
  if (!PlatformInfos.isIOS) return null;
  final String? conversation;
  try {
    conversation = await ApnsPush.takeSharedConversation();
  } catch (e, s) {
    Logs().w('Unterhaltung aus dem Teilen-Vorschlag nicht gelesen', e, s);
    return null;
  }
  if (conversation == null || conversation.isEmpty) return null;
  return sharedConversationRoute(clients, conversation);
}

/// Spendet gesendete Nachrichten und löscht die Spenden verlassener Chats
/// (nur iPhone).
abstract final class ShareSuggestions {
  static final _subscriptions = <String, StreamSubscription<Event>>{};
  static final _lastDonated = <String, DateTime>{};

  static void watch(Client client) {
    if (!PlatformInfos.isIOS || _subscriptions.containsKey(client.clientName)) {
      return;
    }
    _subscriptions[client.clientName] = client.onTimelineEvent.stream.listen(
      (event) => unawaited(
        _onEvent(client, event).catchError((Object e, StackTrace s) {
          Logs().w('Vorschlag fürs Teilen nicht aktualisiert', e, s);
        }),
      ),
    );
  }

  static void unwatch(Client client) {
    _subscriptions.remove(client.clientName)?.cancel();
  }

  static Future<void> _onEvent(Client client, Event event) async {
    final me = client.userID;
    if (isOwnLeave(event, me)) {
      final index = PersonChats.of(client).index.value;
      final conversations = conversationsOfLeftRoom(event.room.id, index);
      for (final c in conversations) {
        _lastDonated.remove('${client.clientName}|$c');
      }
      await ApnsPush.forgetConversations(conversations);
      return;
    }
    if (!isOwnSentMessage(event, me)) return;
    final suggestion = shareSuggestionOf(
      event.room,
      PersonChats.of(client).index.value,
    );
    if (suggestion == null) return;
    final throttleKey = '${client.clientName}|${suggestion.conversation}';
    final now = DateTime.now();
    final last = _lastDonated[throttleKey];
    if (last != null && now.difference(last) < shareSuggestionMinInterval) {
      return;
    }
    _lastDonated[throttleKey] = now;
    final image =
        suggestion.thumbnail ??
        await client.tryDownloadNotificationAvatar(suggestion.avatarUrl);
    await ApnsPush.donateConversation(
      suggestion.toChannel(
        clientName: client.clientName,
        eventId: event.eventId,
        image: image,
      ),
    );
  }
}
