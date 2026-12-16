// ignore_for_file: depend_on_referenced_packages, invalid_use_of_internal_member

import 'dart:convert';

import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/l10n/l10n_de.dart';
import 'package:fluffychat/networks/network_accounts.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:fluffychat/pages/new_group/group_home.dart';
import 'package:fluffychat/person_chat/disappearing_timer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// GET /v3/capabilities von mautrix-whatsapp (pkg/connector/capabilities.go),
// wie Go es schreibt: Felder ohne `allowed` fehlen nicht, sind aber false.
const _whatsappCaps = {
  'resolve_identifier': {'create_dm': true, 'lookup_phone': true},
  'group_creation': {
    'group': {
      'type_description': 'a group chat',
      'name': {'allowed': true, 'max_length': 100},
      'username': {'allowed': false},
      'avatar': {'allowed': false},
      'topic': {'allowed': false},
      'disappear': {
        'allowed': true,
        'settings': {
          'types': ['after_send'],
          'timers': [86400000, 604800000, 7776000000],
        },
      },
      'participants': {'allowed': true, 'required': true, 'min_length': 1},
      'parent': {'allowed': true},
    },
  },
};

// Signal: nach dem Lesen, jede Dauer; Thema und Bild erlaubt (erfunden, so
// wie bridgev2 es beschreiben kann).
const _signalCaps = {
  'group_creation': {
    'group': {
      'type_description': 'a group chat',
      'name': {'allowed': true, 'required': true, 'max_length': 32},
      'avatar': {'allowed': true},
      'topic': {'allowed': true, 'max_length': 480},
      'disappear': {
        'allowed': true,
        'settings': {
          'types': ['after_read'],
        },
      },
      'participants': {'allowed': true, 'min_length': 0, 'max_length': 999},
    },
  },
};

// matrimail mit Gruppen (erfunden, so wie die Bridge es melden soll: eine
// Gruppe je Menge von Adressen, Name optional, mindestens eine Adresse).
const _mailGroupCaps = {
  'group_creation': {
    'group': {
      'type_description': 'an email thread with several addresses',
      'name': {'allowed': true, 'max_length': 200},
      'participants': {'allowed': true, 'required': true, 'min_length': 1},
    },
  },
};

// matrimail heute: keine Gruppen.
const _mailCaps = {
  'resolve_identifier': {'create_dm': true, 'lookup_email': true},
  'group_creation': null,
};

NetworkSpec _spec(String slug) =>
    networkSpecs.firstWhere((s) => (s.slug ?? s.bridge.asset) == slug);

const _connected = NetworkAccount(
  id: '4915112345678',
  title: 'Denny',
  state: 'CONNECTED',
);

void main() {
  final l10n = L10nDe();
  group('Capabilities', () {
    test('WhatsApp: Gruppe mit Name ≤100, Selbstlöschen, ≥1 Teilnehmer', () {
      final caps = ProvisioningCapabilities.fromJson(_whatsappCaps);
      final type = caps.groupTypes.single;
      expect(type.id, 'group');
      expect(groupTypeLabel(l10n, type), 'Gruppe');
      expect(type.name.allowed, isTrue);
      expect(type.name.maxLength, 100);
      expect(type.avatar.allowed, isFalse);
      expect(type.topic.allowed, isFalse);
      expect(type.participants.minLength, 1);
      final disappearing = groupDisappearing(type)!;
      expect(disappearing.type, 'after_send');
      expect(disappearing.presets, [
        DisappearingPreset.off,
        DisappearingPreset.hours24,
        DisappearingPreset.days7,
        DisappearingPreset.days90,
      ]);
      expect(disappearing.supports(const Duration(hours: 1)), isFalse);
    });

    test('Signal: jede Dauer, nach dem Lesen', () {
      final type = ProvisioningCapabilities.fromJson(
        _signalCaps,
      ).groupTypes.single;
      expect(groupDisappearing(type)!.type, 'after_read');
      expect(groupDisappearing(type)!.timers, isNull);
      expect(type.name.required, isTrue);
      expect(type.topic.maxLength, 480);
    });

    test('Mail: keine Gruppentypen, auch ohne Feld', () {
      expect(ProvisioningCapabilities.fromJson(_mailCaps).groupTypes, isEmpty);
      expect(ProvisioningCapabilities.fromJson(const {}).groupTypes, isEmpty);
    });

    test('Selbstlöschen ohne `settings` gibt es nicht', () {
      const type = BridgeGroupType(
        id: 'group',
        disappear: GroupFieldCapability(allowed: true),
      );
      expect(groupDisappearing(type), isNull);
    });
  });

  group('Wo die Gruppe leben kann', () {
    final whatsappCaps = ProvisioningCapabilities.fromJson(_whatsappCaps);

    test('WhatsApp verbunden und mit Gruppentyp: wählbar', () {
      final home = groupHomeOf(
        l10n,
        NetworkOverview(
          spec: _spec('whatsapp'),
          accounts: const [_connected],
          checkedAt: DateTime(2026),
        ),
        capabilities: whatsappCaps,
      )!;
      expect(home.network, ChatNetwork.whatsapp);
      expect(home.available, isTrue);
      expect(home.types.single.id, 'group');
      expect(home.subtitle(l10n), 'Echte WhatsApp-Gruppe · Denny');
    });

    test('Mail verbunden, aber ohne Gruppen: grau mit Grund', () {
      final home = groupHomeOf(
        l10n,
        NetworkOverview(
          spec: _spec('email'),
          accounts: const [NetworkAccount(id: 'a', title: 'a@x.de')],
          checkedAt: DateTime(2026),
        ),
        capabilities: ProvisioningCapabilities.fromJson(_mailCaps),
      )!;
      expect(home.network, ChatNetwork.email);
      expect(home.available, isFalse);
      expect(home.unavailableReason, 'Die Bridge kann keine Gruppen anlegen');
    });

    test('Mail mit Gruppentyp: wählbar wie jedes Netz', () {
      final home = groupHomeOf(
        l10n,
        NetworkOverview(
          spec: _spec('email'),
          accounts: const [
            NetworkAccount(id: 'email:denny@example.org', title: 'denny@x'),
          ],
          checkedAt: DateTime(2026),
        ),
        capabilities: ProvisioningCapabilities.fromJson(_mailGroupCaps),
      )!;
      expect(home.available, isTrue);
      expect(home.isMail, isTrue);
      expect(home.subtitle(l10n), 'Mails an mehrere Adressen · denny@x');
    });

    test('Postfach wie bei einer neuen Einzel-Mail', () {
      GroupHome mail(List<NetworkAccount> accounts) => GroupHome(
        network: ChatNetwork.email,
        spec: _spec('email'),
        accounts: accounts,
      );
      const me = '@denny:family-price.de';
      const privat = NetworkAccount(
        id: 'email:denny@example.org',
        title: 'denny@example.org',
      );
      const arbeit = NetworkAccount(
        id: 'email:d.preis@firma.de',
        title: 'd.preis@firma.de',
      );
      const familie = NetworkAccount(
        id: 'email:familie@example.org',
        title: 'familie@example.org',
      );
      expect(preselectedAccount(mail([arbeit]), me), arbeit.id);
      expect(preselectedAccount(mail([arbeit, privat]), me), privat.id);
      // Zwei passen nicht eindeutig oder keins: selbst wählen.
      expect(preselectedAccount(mail([arbeit, familie]), me), isNull);
      // Login-ID ohne `email:` (UUID): die Adresse steht im Titel.
      const uuid = NetworkAccount(
        id: '6f1c2a3b-0000-4000-8000-000000000000',
        title: 'denny@example.org',
      );
      expect(preselectedAccount(mail([arbeit, uuid]), me), uuid.id);
      // Andere Netze: das erste Konto.
      expect(
        preselectedAccount(
          GroupHome(
            network: ChatNetwork.whatsapp,
            spec: _spec('whatsapp'),
            accounts: const [_connected, privat],
          ),
          me,
        ),
        _connected.id,
      );
    });

    test('nicht verbunden oder nicht eingerichtet: nicht in der Auswahl', () {
      expect(
        groupHomeOf(
          l10n,
          NetworkOverview(spec: _spec('signal'), checkedAt: DateTime(2026)),
        ),
        isNull,
      );
      expect(
        groupHomeOf(
          l10n,
          NetworkOverview(spec: _spec('steam'), notConfigured: true),
        ),
        isNull,
      );
    });

    test('Discord (alte Bridge ohne API): grau', () {
      final home = groupHomeOf(
        l10n,
        NetworkOverview(
          spec: _spec('discord'),
          accounts: const [NetworkAccount(id: 'd', title: 'denny')],
          source: NetworkSource.botChat,
        ),
      )!;
      expect(home.network, ChatNetwork.discord);
      expect(home.available, isFalse);
    });

    test('API nicht erreichbar, abgemeldet, Fähigkeiten unlesbar: grau', () {
      final spec = _spec('whatsapp');
      expect(
        groupHomeOf(
          l10n,
          NetworkOverview(
            spec: spec,
            accounts: const [_connected],
            provisioningUnavailable: true,
          ),
        )!.unavailableReason,
        'Bridge von hier aus nicht erreichbar',
      );
      final loggedOut = groupHomeOf(
        l10n,
        NetworkOverview(
          spec: spec,
          accounts: const [
            NetworkAccount(id: 'x', title: 'Alt', state: 'LOGGED_OUT'),
          ],
        ),
        capabilities: whatsappCaps,
      )!;
      expect(loggedOut.available, isFalse);
      expect(loggedOut.accounts, isEmpty);
      expect(
        groupHomeOf(
          l10n,
          NetworkOverview(spec: spec, accounts: const [_connected]),
          capabilitiesError: 'Zeitüberschreitung',
        )!.unavailableReason,
        'Bridge antwortet nicht: Zeitüberschreitung',
      );
    });

    test('Reihenfolge: Matrix, wählbare Netze, graue Netze', () {
      final signal = GroupHome(
        network: ChatNetwork.signal,
        spec: _spec('signal'),
        types: whatsappCaps.groupTypes,
      );
      final whatsapp = GroupHome(
        network: ChatNetwork.whatsapp,
        spec: _spec('whatsapp'),
        types: whatsappCaps.groupTypes,
      );
      final mail = GroupHome(
        network: ChatNetwork.email,
        spec: _spec('email'),
        unavailableReason: 'Die Bridge kann keine Gruppen anlegen',
      );
      expect(sortGroupHomes([mail, signal, GroupHome.matrix, whatsapp]), [
        GroupHome.matrix,
        whatsapp,
        signal,
        mail,
      ]);
    });
  });

  group('Personen nach Netz', () {
    const me = '@denny:family-price.de';
    const annaWa = '@whatsapp_4915111111111:family-price.de';
    const annaSignal =
        '@signal_0a0b0c0d-1111-4222-8333-444455556666:'
        'family-price.de';
    const bert = '@bert:matrix.org';
    const carlWa = '@whatsapp_4915222222222:family-price.de';

    late Client client;
    setUpAll(() async {
      client = Client(
        'group_creation_test',
        database: await MatrixSdkDatabase.init(
          'group_creation_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    Room dm(String id, String partner, String name, {String topic = ''}) {
      final r = Room(
        id: RoomId(id),
        client: client,
        membership: Membership.join,
        summary: RoomSummary.fromJson({
          'm.heroes': [partner],
          'm.joined_member_count': 2,
        }),
      );
      r.setState(
        StrippedStateEvent(
          type: EventTypes.RoomMember,
          content: {'membership': 'join', 'displayname': name},
          senderId: UserId(partner),
          stateKey: partner,
        ),
      );
      if (topic.isNotEmpty) {
        r.setState(
          StrippedStateEvent(
            type: EventTypes.RoomTopic,
            content: {'topic': topic},
            senderId: UserId(partner),
            stateKey: '',
          ),
        );
      }
      return r;
    }

    late List<ContactPerson> people;
    setUp(() {
      final rooms = [
        dm('!wa:x', annaWa, 'Anna (WA)'),
        // Signal verrät die Nummer im Thema: dieselbe Person wie bei WhatsApp.
        dm('!sig:x', annaSignal, 'Anna S.', topic: 'Signal +49 151 11111111'),
        dm('!bert:x', bert, 'Bert'),
        dm('!bot:x', '@whatsappbot:family-price.de', 'WhatsApp bridge bot'),
      ];
      client.rooms.addAll(rooms);
      addTearDown(() => rooms.forEach(client.rooms.remove));
      people = buildContactIndex(client, const [
        ContactBookEntry(
          id: '1',
          displayName: 'Anna Adler',
          phones: [ContactPhone(label: 'mobil', value: '0151 11111111')],
          emails: [],
        ),
        // Bei WhatsApp, aber noch ohne Chat.
        ContactBookEntry(
          id: '2',
          displayName: 'Carl',
          phones: [ContactPhone(label: 'mobil', value: '0152 22222222')],
          emails: [],
        ),
      ]).people;
    });

    String? reach(ContactPerson p) => p.name == 'Carl' ? '4915222222222' : null;

    test('WhatsApp: nur WhatsApp-Ghosts, mit Adressbuch-Namen', () {
      final list = groupCandidates(
        ChatNetwork.whatsapp,
        people,
        ownUserId: me,
        whatsAppDigits: reach,
      );
      expect(list.map((c) => c.userId), [annaWa, carlWa]);
      expect(list.first.name, 'Anna Adler');
      expect(list.first.detail, '+4915111111111');
      expect(list.first.person!.networks, [
        ChatNetwork.whatsapp,
        ChatNetwork.signal,
      ]);
      expect(list.last.name, 'Carl');
    });

    test('Signal: dieselbe zusammengeführte Person mit ihrem Signal-Konto', () {
      final list = groupCandidates(ChatNetwork.signal, people, ownUserId: me);
      expect(list.map((c) => c.userId), [annaSignal]);
      expect(list.single.name, 'Anna Adler');
      expect(list.single.matches('0151 1111'), isTrue);
    });

    test('Matrix: echte Matrix-Nutzer und Verzeichnis, keine Ghosts', () {
      final list = groupCandidates(
        ChatNetwork.matrix,
        people,
        ownUserId: me,
        directory: [
          Profile(userId: UserId('@clara:family-price.de'), displayName: 'C'),
          Profile(userId: UserId(annaWa), displayName: 'Anna (WA)'),
          Profile(userId: UserId('@signalbot:family-price.de')),
          Profile(userId: UserId(me), displayName: 'Ich'),
          Profile(userId: UserId(bert), displayName: 'Bert'),
        ],
      );
      expect(list.map((c) => c.userId), [bert, '@clara:family-price.de']);
      expect(list.first.detail, bert);
    });

    test('Verzeichnis im Netz: Ghosts nur vom eigenen Server', () {
      final list = groupCandidates(
        ChatNetwork.whatsapp,
        const [],
        ownUserId: me,
        directory: [
          Profile(
            userId: UserId('@whatsapp_4917333:family-price.de'),
            displayName: 'Dora (WA)',
          ),
          Profile(userId: UserId('@whatsapp_4917444:other.org')),
          Profile(userId: UserId(bert)),
        ],
      );
      expect(list.map((c) => c.userId), ['@whatsapp_4917333:family-price.de']);
      expect(list.single.name, 'Dora');
      expect(list.single.detail, '+4917333');
    });

    test('Claude-Code-Sitzungen sind niemand', () {
      expect(
        groupCandidates(
          ChatNetwork.claudeCode,
          const [],
          ownUserId: me,
          directory: [
            Profile(userId: UserId('@claudecode_abc:family-price.de')),
          ],
        ),
        isEmpty,
      );
    });
  });

  group('Mail: Adressen als Teilnehmer', () {
    const me = '@denny:family-price.de';
    const annaGhost = '@email_email=3aanna=40x.de:family-price.de';

    late Client client;
    setUpAll(() async {
      client = Client(
        'group_creation_mail_test',
        database: await MatrixSdkDatabase.init(
          'group_creation_mail_test',
          database: await databaseFactoryFfi.openDatabase(':memory:'),
          sqfliteFactory: databaseFactoryFfi,
        ),
      );
    });

    test('Mail-Ghosts, Adressen aus den Kontakten und eine von Hand', () {
      final room = Room(
        id: RoomId('!mail-anna:x'),
        client: client,
        membership: Membership.join,
        summary: RoomSummary.fromJson({
          'm.heroes': [annaGhost],
          'm.joined_member_count': 2,
        }),
      );
      room.setState(
        StrippedStateEvent(
          type: EventTypes.RoomMember,
          content: {'membership': 'join', 'displayname': 'Anna'},
          senderId: UserId(annaGhost),
          stateKey: annaGhost,
        ),
      );
      client.rooms.add(room);
      addTearDown(() => client.rooms.remove(room));
      final people = buildContactIndex(client, const [
        ContactBookEntry(
          id: '1',
          displayName: 'Anna Adler',
          phones: [],
          // Die erste hat schon einen Mail-Chat, die zweite noch nicht.
          emails: ['anna@x.de', 'Anna.Arbeit@Firma.de'],
        ),
        ContactBookEntry(
          id: '2',
          displayName: 'Bert',
          phones: [],
          emails: ['bert@y.de'],
        ),
      ]).people;

      final list = groupCandidates(
        ChatNetwork.email,
        people,
        ownUserId: me,
        directory: [
          // Derselbe Ghost noch einmal aus dem Verzeichnis: zählt nicht doppelt.
          Profile(userId: UserId(annaGhost), displayName: 'Anna'),
          Profile(userId: UserId('@whatsapp_4915:family-price.de')),
        ],
        typedAddress: ' Neu@Example.org ',
      );
      expect(list.map((c) => c.userId), [
        annaGhost,
        'anna.arbeit@firma.de',
        'bert@y.de',
        'neu@example.org',
      ]);
      expect(list[0].name, 'Anna Adler');
      expect(list[0].detail, 'anna@x.de');
      expect(list[1].name, 'Anna Adler');
      expect(list[1].detail, 'anna.arbeit@firma.de');
      expect(list.last.name, 'neu@example.org');

      // Die getippte Adresse gibt es schon: nicht doppelt.
      expect(
        groupCandidates(
          ChatNetwork.email,
          people,
          ownUserId: me,
          typedAddress: 'bert@y.de',
        ).where((c) => c.userId == 'bert@y.de'),
        hasLength(1),
      );
      // Keine Adresse: kein Eintrag; Adressen zählen nur bei Mail.
      expect(
        groupCandidates(
          ChatNetwork.email,
          const [],
          ownUserId: me,
          typedAddress: 'bert',
        ),
        isEmpty,
      );
      expect(
        groupCandidates(
          ChatNetwork.whatsapp,
          people,
          ownUserId: me,
          typedAddress: 'neu@example.org',
        ),
        isEmpty,
      );
    });

    test('Adressen gehen roh an create_group, Absage findet den Namen', () {
      final type = ProvisioningCapabilities.fromJson(
        _mailGroupCaps,
      ).groupTypes.single;
      expect(
        groupInputProblem(l10n, type, participants: 0),
        'Wähle mindestens eine Person aus.',
      );
      expect(
        createGroupBody(
          type,
          participants: [annaGhost, 'neu@example.org'],
          name: 'Ausflug',
        ),
        {
          'participants': [annaGhost, 'neu@example.org'],
          'name': {'name': 'Ausflug'},
        },
      );
      // Die Bridge meldet den Ghost der Adresse zurück, gewählt war sie roh.
      expect(
        failedParticipantName(
          const FailedGroupParticipant(
            networkUserId: 'email:neu@example.org',
            userId: '@email_email=3aneu=40example.org:family-price.de',
          ),
          names: {'neu@example.org': 'Neu'},
        ),
        'Neu',
      );
    });

    test('Mail-Adresse erkennen', () {
      expect(isEmailAddress('a@b.de'), isTrue);
      expect(isEmailAddress(' a.b+c@sub.example.org '), isTrue);
      expect(isEmailAddress('a@b'), isFalse);
      expect(isEmailAddress('@denny:family-price.de'), isFalse);
      expect(isEmailAddress('Anna <a@b.de>'), isFalse);
    });
  });

  group('Eingaben laut Bridge', () {
    final whatsapp = ProvisioningCapabilities.fromJson(
      _whatsappCaps,
    ).groupTypes.single;
    final signal = ProvisioningCapabilities.fromJson(
      _signalCaps,
    ).groupTypes.single;

    test('Teilnehmer und Pflichtfelder', () {
      expect(
        groupInputProblem(l10n, whatsapp, participants: 0),
        'Wähle mindestens eine Person aus.',
      );
      expect(groupInputProblem(l10n, whatsapp, participants: 1), isNull);
      expect(groupInputProblem(l10n, signal, participants: 0), 'Name fehlt.');
      expect(
        groupInputProblem(l10n, signal, participants: 1000, name: 'x'),
        'Höchstens 999 Personen.',
      );
    });

    test('Länge wie die Bridge: Bytes, Umlaute zählen doppelt', () {
      expect(
        groupInputProblem(l10n, whatsapp, participants: 1, name: 'a' * 100),
        isNull,
      );
      expect(
        groupInputProblem(l10n, whatsapp, participants: 1, name: 'ä' * 51),
        startsWith('Name ist zu lang'),
      );
      // Thema darf WhatsApp beim Anlegen nicht: wird nicht geprüft.
      expect(
        groupInputProblem(l10n, whatsapp, participants: 1, topic: 'x' * 5000),
        isNull,
      );
    });

    test('Body für create_group: nur Erlaubtes', () {
      final body = createGroupBody(
        whatsapp,
        participants: ['@whatsapp_4915111111111:family-price.de'],
        name: '  Familie ',
        topic: 'nicht erlaubt',
        avatarUrl: Uri.parse('mxc://family-price.de/abc'),
        disappear: const Duration(days: 7),
      );
      expect(body, {
        'participants': ['@whatsapp_4915111111111:family-price.de'],
        'name': {'name': 'Familie'},
        'disappear': {'type': 'after_send', 'timer': 604800000},
      });
      // Eine Dauer, die WhatsApp nicht kennt, und „Aus“ fallen weg.
      expect(
        createGroupBody(
          whatsapp,
          participants: const [],
          disappear: const Duration(hours: 1),
        ),
        {'participants': <String>[]},
      );
      expect(
        createGroupBody(
          signal,
          participants: const [],
          name: 'Team',
          topic: 'Planung',
          avatarUrl: Uri.parse('mxc://x/y'),
          disappear: const Duration(hours: 24),
        ),
        {
          'participants': <String>[],
          'name': {'name': 'Team'},
          'topic': {'topic': 'Planung'},
          'avatar': {'url': 'mxc://x/y'},
          'disappear': {'type': 'after_read', 'timer': 86400000},
        },
      );
    });
  });

  group('Anlegen über die Provisioning-API', () {
    test('Pfad, Konto, Body und Antwort mit abgelehnten Teilnehmern', () async {
      late http.Request sent;
      final api = BridgeProvisioning(
        homeserver: Uri.parse('https://family-price.de'),
        slug: 'whatsapp',
        userId: '@denny:family-price.de',
        accessToken: () => 'tok',
        httpClient: MockClient((r) async {
          sent = r;
          return http.Response(
            jsonEncode({
              'id': '120363000000000000@g.us',
              'mxid': '!gruppe:family-price.de',
              'failed_participants': {
                '4915222222222@s.whatsapp.net': {
                  'reason': 'error 403',
                  'invite_event_type': 'm.room.message',
                  'invite_content': {
                    'msgtype': 'm.text',
                    'body': 'Invitation to join my WhatsApp group',
                    'fi.mau.whatsapp.invite': {'jid': '1@g.us', 'code': 'c'},
                  },
                  'user_mxid': '@whatsapp_4915222222222:family-price.de',
                  'dm_room_mxid': '!carl:family-price.de',
                },
                'lid-99@lid': {'reason': 'error 409'},
              },
            }),
            200,
          );
        }),
      );
      final created = await api.createGroup('group', {
        'participants': ['@whatsapp_4915111111111:family-price.de'],
      }, loginId: '4915112345678');
      expect(sent.method, 'POST');
      expect(
        sent.url.path,
        '/_matrix/provision/whatsapp/v3/create_group/group',
      );
      expect(sent.url.queryParameters, {
        'user_id': '@denny:family-price.de',
        'login_id': '4915112345678',
      });
      expect(sent.headers['Authorization'], 'Bearer tok');
      expect(jsonDecode(sent.body), {
        'participants': ['@whatsapp_4915111111111:family-price.de'],
      });

      expect(created.roomId, '!gruppe:family-price.de');
      expect(created.failed, hasLength(2));
      final carl = created.failed.first;
      expect(carl.canInvite, isTrue);
      expect(carl.inviteContent!['fi.mau.whatsapp.invite'], isNotNull);
      expect(
        failedParticipantName(
          carl,
          names: {'@whatsapp_4915222222222:family-price.de': 'Carl'},
        ),
        'Carl',
      );
      expect(failedParticipantReason(l10n, carl), contains('Einladung'));

      final other = created.failed.last;
      expect(other.canInvite, isFalse);
      expect(failedParticipantName(other, names: const {}), 'lid-99@lid');
      expect(
        failedParticipantReason(l10n, other),
        'Vom Netz abgelehnt (error 409).',
      );
    });

    test(
      'Ohne Konto kein login_id; Fähigkeiten unter /v3/capabilities',
      () async {
        final paths = <Uri>[];
        final api = BridgeProvisioning(
          homeserver: Uri.parse('https://family-price.de'),
          slug: 'signal',
          userId: '@denny:family-price.de',
          accessToken: () => 'tok',
          httpClient: MockClient((r) async {
            paths.add(r.url);
            return http.Response(
              jsonEncode(
                r.url.path.endsWith('capabilities') ? _signalCaps : {},
              ),
              200,
            );
          }),
        );
        final caps = await api.capabilities();
        await api.createGroup('group', const {});
        expect(caps.groupTypes.single.id, 'group');
        expect(paths.first.path, '/_matrix/provision/signal/v3/capabilities');
        expect(paths.last.queryParameters, {
          'user_id': '@denny:family-price.de',
        });
      },
    );
  });
}
