// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:matrix/matrix.dart';

// Upstream-PR krille-chan/fluffychat#3160: Ohne MSC4028 blockiert die
// Raum-Regel „nur Erwähnungen“ jeden Push für verschlüsselte Events, auch
// Erwähnungen, weil der Server den Inhalt nicht lesen kann. Eine Override-Regel
// je Raum (`encrypted_wakeup.<raum>`) weckt das Gerät für jedes
// `m.room.encrypted` des Raums; nach dem Entschlüsseln passt sie nicht mehr
// (Typ ist dann z. B. `m.room.message`), und die Raum-Regel filtert alles
// außer Erwähnungen heraus. Am iPhone entscheidet das die Notification Service
// Extension (`NotificationService.swift`, `MentionCheck.swift`).

/// Messenger: Weck-Regeln aus (16.12.2026). Ohne das Entitlement
/// `com.apple.developer.usernotifications.filtering` kann die Extension am
/// iPhone eine Mitteilung nicht verstecken: Liefert sie einen leeren Inhalt
/// aus, zeigt iOS den ursprünglichen Push („Neue Nachricht“). Jede Weck-Regel
/// brachte so bei jeder Nachricht einer stummen Gruppe eine Mitteilung.
/// Stumm heißt deshalb: kein Push. Erwähnungen in stummen verschlüsselten
/// Räumen meldet nur die laufende App (Mac). Mit dem Entitlement wieder auf
/// `true`; der Abgleich beim Start legt die Regeln dann neu an.
const encryptedRoomWakeupEnabled = false;

extension RoomPushRuleStateExtension on Room {
  static const String encryptedRoomWakeupRulePrefix = 'encrypted_wakeup.';

  String get _encryptedRoomWakeupRuleId => '$encryptedRoomWakeupRulePrefix$id';

  PushRuleState get effectivePushRuleState => pushRuleState;

  Future<void> setEffectivePushRuleState(PushRuleState newState) async {
    if (!encrypted) {
      await _deleteEncryptedRoomWakeupRule();
      await setPushRuleState(newState);
      return;
    }

    switch (newState) {
      case PushRuleState.notify:
        if (pushRuleState != PushRuleState.notify) {
          await setPushRuleState(PushRuleState.notify);
        }
        await _deleteEncryptedRoomWakeupRule();
        break;
      case PushRuleState.mentionsOnly:
        if (pushRuleState != PushRuleState.mentionsOnly) {
          await setPushRuleState(PushRuleState.mentionsOnly);
        }
        if (encryptedRoomWakeupEnabled) {
          await _setEncryptedRoomWakeupRule();
        } else {
          await _deleteEncryptedRoomWakeupRule();
        }
        break;
      case PushRuleState.dontNotify:
        await _deleteEncryptedRoomWakeupRule();
        await setPushRuleState(PushRuleState.dontNotify);
        break;
    }
  }

  Future<void> _setEncryptedRoomWakeupRule() async {
    await client.setPushRule(
      PushRuleKind.override,
      _encryptedRoomWakeupRuleId,
      ['notify'],
      conditions: encryptedRoomWakeupConditions(id),
    );
  }

  Future<void> _deleteEncryptedRoomWakeupRule() async {
    if (!client.hasEncryptedRoomWakeupRule(id)) return;
    await client.deletePushRule(
      PushRuleKind.override,
      _encryptedRoomWakeupRuleId,
    );
  }
}

/// Bedingungen der Weck-Regel: jedes verschlüsselte Event im Raum [roomId].
List<PushCondition> encryptedRoomWakeupConditions(String roomId) => [
  PushCondition(
    kind: PushRuleConditions.eventMatch.name,
    key: 'type',
    pattern: EventTypes.Encrypted,
  ),
  PushCondition(
    kind: PushRuleConditions.eventMatch.name,
    key: 'room_id',
    pattern: roomId,
  ),
];

extension EncryptedRoomWakeupRuleExtension on Client {
  bool hasEncryptedRoomWakeupRule(String roomId) {
    final ruleId =
        '${RoomPushRuleStateExtension.encryptedRoomWakeupRulePrefix}$roomId';
    return globalPushRules?.override?.any((rule) => rule.ruleId == ruleId) ??
        false;
  }

  bool isEncryptedRoomWakeupRule(PushRule rule) {
    if (!rule.ruleId.startsWith(
      RoomPushRuleStateExtension.encryptedRoomWakeupRulePrefix,
    )) {
      return false;
    }

    final conditions = rule.conditions;
    if (conditions == null) return false;

    final matchesEncryptedEvents = conditions.any(
      (condition) =>
          condition.kind == PushRuleConditions.eventMatch.name &&
          condition.key == 'type' &&
          condition.pattern == EventTypes.Encrypted,
    );
    final matchesARoom = conditions.any(
      (condition) =>
          condition.kind == PushRuleConditions.eventMatch.name &&
          condition.key == 'room_id',
    );
    return matchesEncryptedEvents && matchesARoom;
  }

  /// Messenger: Räume, die schon vor diesem Stand auf „nur Erwähnungen“
  /// standen oder die eine Bridge per Double-Puppet stumm geschaltet hat
  /// (WhatsApp-Stummschaltung → Raum-Regel ohne Aktionen), haben keine
  /// Weck-Regel. Einmal je Start abgleichen: fehlende anlegen, überzählige
  /// (Raum steht nicht mehr auf „nur Erwähnungen“ oder ist verlassen) löschen.
  /// Räume, die der Client nicht kennt, bleiben unberührt. Fehler nur ins Log.
  Future<void> ensureEncryptedRoomWakeupRules() async {
    for (final change in encryptedRoomWakeupRuleChanges(this)) {
      final ruleId =
          '${RoomPushRuleStateExtension.encryptedRoomWakeupRulePrefix}'
          '${change.roomId}';
      try {
        if (change.add) {
          await setPushRule(PushRuleKind.override, ruleId, [
            'notify',
          ], conditions: encryptedRoomWakeupConditions(change.roomId));
        } else {
          await deletePushRule(PushRuleKind.override, ruleId);
        }
      } catch (e) {
        Logs().w('Weck-Regel $ruleId nicht abgeglichen', e);
      }
    }
  }
}

/// Messenger: Was [Client.ensureEncryptedRoomWakeupRules] ändern würde, ohne
/// den Server anzufassen (für Tests). Mit [enabled] = false (siehe
/// [encryptedRoomWakeupEnabled]) fallen alle Weck-Regeln weg, auch die von
/// Räumen, die der Client nicht kennt.
List<({String roomId, bool add})> encryptedRoomWakeupRuleChanges(
  Client client, {
  bool enabled = encryptedRoomWakeupEnabled,
}) {
  final changes = <({String roomId, bool add})>[];
  const wakeupPrefix = RoomPushRuleStateExtension.encryptedRoomWakeupRulePrefix;
  if (!enabled) {
    for (final rule in client.globalPushRules?.override ?? const <PushRule>[]) {
      if (!client.isEncryptedRoomWakeupRule(rule)) continue;
      changes.add((
        roomId: rule.ruleId.substring(wakeupPrefix.length),
        add: false,
      ));
    }
    return changes;
  }
  for (final room in client.rooms) {
    if (room.membership != Membership.join || !room.encrypted) continue;
    if (room.pushRuleState != PushRuleState.mentionsOnly) continue;
    if (client.hasEncryptedRoomWakeupRule(room.id)) continue;
    changes.add((roomId: room.id, add: true));
  }
  const prefix = RoomPushRuleStateExtension.encryptedRoomWakeupRulePrefix;
  for (final rule in client.globalPushRules?.override ?? const <PushRule>[]) {
    if (!client.isEncryptedRoomWakeupRule(rule)) continue;
    final roomId = rule.ruleId.substring(prefix.length);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) continue;
    final stillWanted =
        room.membership == Membership.join &&
        room.pushRuleState == PushRuleState.mentionsOnly;
    if (!stillWanted) changes.add((roomId: roomId, add: false));
  }
  return changes;
}

extension SyncUpdatePushRuleStateExtension on SyncUpdate {
  bool get hasPushRuleStateUpdate =>
      accountData?.any((accountData) => accountData.type == 'm.push_rules') ??
      false;
}
