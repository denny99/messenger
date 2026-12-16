import 'package:fluffychat/l10n/l10n.dart';

import 'provisioning.dart';

/// Kurze Texte für die Anmeldung über die Provisioning-API, in der Sprache
/// der App (Keys `networkLogin…` in den ARB-Dateien).
///
/// Die Bridges schicken ihre Anleitungen auf Englisch und für den Bot-Chat
/// geschrieben (Überschriften, Emoji, `!bot help`). Die App ersetzt sie hier
/// anhand von Netz ([slug] aus `NetworkSpec`), Anmeldeweg, `step_id` und
/// Feld-`id` durch eigene, kurze Texte. Alles Unbekannte bleibt beim Original
/// der Bridge, nur von Bot-Befehlen und Trennlinien befreit und in Hauptsatz
/// und Hilfe geteilt. Englische Beschreibungen und Hilfetexte der Bridge
/// blendet die App nur aus, wenn sie selbst deutsch ist.
///
/// Quellen der Originaltexte: mautrix-whatsapp `pkg/connector/login.go`,
/// mautrix-signal v0.2611.0 `pkg/connector/login.go`, matrix-steam-bridge
/// `pkg/connector/login.go`, matrimail `pkg/connector/login.go` und
/// `login_validation.go`, Zuhause und TeamSpeak (schon deutsch).

/// Was die Seite zu einem Schritt zeigt.
class LoginStepText {
  /// Ein, zwei kurze Sätze über den Feldern oder unter dem Code.
  final String lead;

  /// Liste, die sichtbar bleiben muss (z. B. die Ordner des Postfachs).
  final List<LoginListLine> items;

  /// Zusätzliche Hinweise, eingeklappt unter [helpTitle].
  final List<String> help;
  final String helpTitle;

  /// Die Bridge hat die letzte Eingabe abgelehnt und fragt erneut.
  final String? problem;

  /// Beschriftung des Hauptknopfs.
  final String button;

  /// Ohne [helpTitle] heißt die Hilfe „Hilfe“, ohne [button] heißt der Knopf
  /// „Weiter“ (beides aus [l10n]).
  LoginStepText(
    L10n l10n, {
    this.lead = '',
    this.items = const [],
    this.help = const [],
    String? helpTitle,
    this.problem,
    String? button,
  }) : helpTitle = helpTitle ?? l10n.help,
       button = button ?? l10n.next;
}

/// Eine Zeile von [LoginStepText.items]; [header] ist eine Zwischenüberschrift.
class LoginListLine {
  final String text;
  final bool header;
  const LoginListLine(this.text, {this.header = false});

  @override
  bool operator ==(Object other) =>
      other is LoginListLine && other.text == text && other.header == header;

  @override
  int get hashCode => Object.hash(text, header);

  @override
  String toString() => header ? '## $text' : text;
}

/// Beschriftung eines Eingabefelds.
class LoginFieldText {
  final String label;
  final String? helper;
  const LoginFieldText(this.label, [this.helper]);
}

/// Englische Texte der Bridge fallen nur weg, wenn die App deutsch ist; sonst
/// sind sie besser als nichts.
bool _hideAsEnglish(L10n l10n, String s) =>
    l10n.localeName.startsWith('de') && _looksEnglish(s);

// ---------------------------------------------------------------------------
// Anmeldewege

/// Name und Beschreibung eines Anmeldewegs nach `slug/flow-id`.
(String, String)? _knownFlow(L10n l10n, String key) => switch (key) {
  'whatsapp/qr' => (
    l10n.scanQrCode,
    l10n.networkLoginFlowWhatsappQrDescription,
  ),
  'whatsapp/phone' => (
    l10n.networkLoginFlowWhatsappPhone,
    l10n.networkLoginFlowWhatsappPhoneDescription,
  ),
  'signal/qr' => (l10n.scanQrCode, l10n.networkLoginFlowSignalQrDescription),
  'steam/password' => (
    l10n.networkLoginFlowPassword,
    l10n.networkLoginFlowSteamPasswordDescription,
  ),
  'steam/qr' => (l10n.scanQrCode, l10n.networkLoginFlowSteamQrDescription),
  'email/email-password' => (
    l10n.networkLoginFlowEmailPassword,
    l10n.networkLoginFlowEmailPasswordDescription,
  ),
  'email/email-oauth-gmail' => (
    l10n.networkLoginFlowGmailOauth,
    l10n.networkLoginFlowGmailOauthDescription,
  ),
  // Eigenname, in jeder Sprache gleich.
  'zuhause/ha' => (
    'Home Assistant',
    l10n.networkLoginFlowHomeAssistantDescription,
  ),
  _ => null,
};

/// Für Netze ohne eigenen Eintrag (Telegram und neue Bridges).
String? _genericFlowName(L10n l10n, String flowId) => switch (flowId) {
  'qr' => l10n.scanQrCode,
  'phone' => l10n.networkLoginFlowPhone,
  'password' => l10n.networkLoginFlowPassword,
  _ => null,
};

/// Name des Anmeldewegs [flow] in der Sprache der App; sonst der der Bridge.
String loginFlowName(L10n l10n, String? slug, BridgeLoginFlow flow) =>
    _knownFlow(l10n, '$slug/${flow.id}')?.$1 ??
    _genericFlowName(l10n, flow.id) ??
    (flow.name.isEmpty ? flow.id : flow.name);

/// Kurze Beschreibung des Anmeldewegs; null, wenn es keine eigene gibt und
/// die der Bridge englisch wäre (nur bei deutscher App).
String? loginFlowDescription(L10n l10n, String? slug, BridgeLoginFlow flow) {
  final known = _knownFlow(l10n, '$slug/${flow.id}');
  if (known != null) return known.$2;
  final d = flow.description.trim();
  if (d.isEmpty || _hideAsEnglish(l10n, d)) return null;
  return d;
}

// ---------------------------------------------------------------------------
// Schritte

List<String> _appPasswordHelp(L10n l10n) => [
  l10n.networkLoginAppPasswordGmail,
  l10n.networkLoginAppPasswordOutlook,
  l10n.networkLoginAppPasswordYahoo,
  l10n.networkLoginAppPasswordIcloud,
  l10n.networkLoginAppPasswordOthers,
];

/// Eigener Text eines Schritts nach `slug/step_id`.
LoginStepText? _knownStep(L10n l10n, String key) => switch (key) {
  // WhatsApp
  'whatsapp/fi.mau.whatsapp.login.qr' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepWhatsappQr,
  ),
  'whatsapp/fi.mau.whatsapp.login.phone' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepWhatsappPhone,
    button: l10n.networkLoginRequestCode,
  ),
  'whatsapp/fi.mau.whatsapp.login.code' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepWhatsappCode,
    help: [l10n.networkLoginStepWhatsappCodeHelp],
  ),
  // Signal
  'signal/fi.mau.signal.login.qr' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepSignalQr,
  ),
  // Steam
  'steam/password' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepSteamPassword,
    button: l10n.signIn,
  ),
  'steam/guard_code' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepSteamGuardCode,
  ),
  'steam/email_code' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepSteamEmailCode,
  ),
  'steam/device_confirmation' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepSteamDeviceConfirmation,
  ),
  'steam/qr_display' => LoginStepText(l10n, lead: l10n.networkLoginStepSteamQr),
  // E-Mail (matrimail)
  'email/credentials' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepEmailCredentials,
    help: _appPasswordHelp(l10n),
    helpTitle: l10n.networkLoginCreateAppPassword,
    button: l10n.signIn,
  ),
  'email/oauth_email' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepGmailAddress,
    help: [
      l10n.networkLoginStepGmailAccessTypeEmpty,
      l10n.networkLoginStepGmailAccessTypeFull,
    ],
  ),
  'email/oauth_wait' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepGmailOauthWait,
  ),
  'email/folder_selection' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepEmailFolders,
  ),
  'email/confirmation' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepEmailConfirmation,
    button: l10n.networkLoginConfirm,
  ),
  // Zuhause: schon deutsch, nur kürzer.
  'zuhause/de.family-price.zuhause.input' => LoginStepText(
    l10n,
    lead: l10n.networkLoginStepHomeAssistant,
    button: l10n.networkLoginConnect,
  ),
  _ => null,
};

final _numbered = RegExp(r'^\s*(\d+)\.\s+(.*)$');
final _bullet = RegExp(r'^\s*[•\-*]\s+(.*)$');

/// Text für [step] von Netz [slug]. [qrHint] ist der Hinweis aus
/// `NetworkSpec` für QR-Schritte ohne eigenen Eintrag.
LoginStepText loginStepText(
  L10n l10n,
  String? slug,
  BridgeLoginStep step, {
  String? qrHint,
}) {
  final key = '$slug/${step.stepId}';
  final known = _knownStep(l10n, key);
  final original = step.instructions.trim();
  if (known != null) {
    return switch (key) {
      'email/folder_selection' => LoginStepText(
        l10n,
        lead: known.lead,
        items: _folderLines(l10n, original),
        problem: original.startsWith('✅')
            ? null
            : l10n.networkLoginFolderNumbersProblem,
        button: known.button,
      ),
      'email/confirmation' => LoginStepText(
        l10n,
        lead: known.lead,
        items: [
          for (final line in original.split('\n'))
            if (_bullet.firstMatch(line) case final m?)
              LoginListLine(_stripMarkdown(m.group(1)!)),
        ],
        problem: original.startsWith('📋')
            ? null
            : l10n.networkLoginConfirmationProblem,
        button: known.button,
      ),
      'steam/guard_code' ||
      'steam/email_code' when original.startsWith('Incorrect') => LoginStepText(
        l10n,
        lead: known.lead,
        problem: l10n.networkLoginWrongCode,
        button: known.button,
      ),
      'email/oauth_wait' when original.startsWith('⏳') => LoginStepText(
        l10n,
        lead: l10n.networkLoginStepGmailOauthPending,
      ),
      _ => known,
    };
  }
  if (step.type == LoginStepType.displayAndWait &&
      step.displayType == LoginDisplayType.qr &&
      qrHint != null) {
    return LoginStepText(l10n, lead: qrHint);
  }
  return fallbackStepText(l10n, original);
}

/// Unbekannte Anleitung der Bridge: ohne Bot-Befehle, Code-Blöcke und
/// Trennlinien; der erste richtige Absatz wird zum Hauptsatz, der Rest zur
/// eingeklappten Hilfe. [l10n] liefert nur „Hilfe“ und „Weiter“.
LoginStepText fallbackStepText(L10n l10n, String markdown) {
  final paragraphs = <List<String>>[[]];
  var inFence = false;
  for (final raw in markdown.split('\n')) {
    if (raw.trimLeft().startsWith('```')) {
      inFence = !inFence;
      continue;
    }
    if (inFence) continue;
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      if (paragraphs.last.isNotEmpty) paragraphs.add([]);
      continue;
    }
    if (line.startsWith('    ')) continue; // eingerückter Befehl
    if (RegExp(r'^[━─=_-]{5,}$').hasMatch(line.trim())) continue;
    if (RegExp(r'`![a-z]').hasMatch(line)) continue; // `!bot …`
    paragraphs.last.add(line);
  }
  final blocks = [
    for (final p in paragraphs)
      if (p.isNotEmpty) p,
  ];
  // Eine reine Überschrift („**Matrimail Login**“) ist kein Hauptsatz.
  while (blocks.length > 1 &&
      blocks.first.length == 1 &&
      RegExp(r'^\*\*[^*]+\*\*:?$').hasMatch(blocks.first.single.trim())) {
    blocks.removeAt(0);
  }
  if (blocks.isEmpty) return LoginStepText(l10n);
  final lead = blocks.first.map((l) => l.trim()).join(' ');
  final help = <String>[];
  for (final block in blocks.skip(1)) {
    for (final line in block) {
      final bullet = _bullet.firstMatch(line);
      if (bullet != null) {
        help.add(bullet.group(1)!.trim());
      } else if (_bullet.hasMatch(block.first) || help.isEmpty) {
        help.add(line.trim());
      } else if (line.startsWith(' ') && help.isNotEmpty) {
        help[help.length - 1] = '${help.last} ${line.trim()}';
      } else {
        help.add(line.trim());
      }
    }
  }
  return LoginStepText(l10n, lead: lead, help: help);
}

List<LoginListLine> _folderLines(L10n l10n, String instructions) {
  // Links die Überschriften der Bridge (englisch), rechts die eigenen.
  final headers = {
    'Standard Folders:': l10n.networkLoginFoldersStandard,
    'Labels/Custom Folders:': l10n.networkLoginFoldersLabels,
    'System Folders:': l10n.networkLoginFoldersSystem,
  };
  final lines = <LoginListLine>[];
  for (final line in instructions.split('\n')) {
    final plain = _stripMarkdown(line).trim();
    final header = headers.entries
        .where((e) => plain.startsWith(e.key))
        .firstOrNull;
    if (header != null) {
      lines.add(LoginListLine(header.value, header: true));
      continue;
    }
    final m = _numbered.firstMatch(line);
    if (m != null) {
      lines.add(LoginListLine('${m.group(1)}. ${_stripMarkdown(m.group(2)!)}'));
    }
  }
  return lines;
}

// ---------------------------------------------------------------------------
// Felder

/// Feld nach `slug/step_id/feld-id`.
LoginFieldText? _knownField(L10n l10n, String key) => switch (key) {
  'whatsapp/fi.mau.whatsapp.login.phone/phone_number' => LoginFieldText(
    l10n.networkLoginFieldPhoneNumber,
    l10n.networkLoginFieldPhoneNumberHelper,
  ),
  'steam/password/username' => LoginFieldText(
    l10n.networkLoginFieldSteamUsername,
    l10n.networkLoginFieldSteamUsernameHelper,
  ),
  'steam/password/password' => LoginFieldText(l10n.password),
  'steam/guard_code/guard_code' => LoginFieldText(
    l10n.networkLoginFieldSteamGuardCode,
  ),
  'steam/email_code/email_code' => LoginFieldText(
    l10n.networkLoginFieldEmailCode,
  ),
  'email/credentials/email' => LoginFieldText(
    l10n.networkLoginFieldEmailAddress,
  ),
  'email/credentials/password' => LoginFieldText(
    l10n.networkLoginFieldPasswordOrAppPassword,
  ),
  'email/oauth_email/email' => LoginFieldText(
    l10n.networkLoginFieldGmailAddress,
  ),
  'email/oauth_email/scope_mode' => LoginFieldText(
    l10n.networkLoginFieldAccessType,
    l10n.networkLoginFieldAccessTypeHelper,
  ),
  'email/folder_selection/folder_selection' => LoginFieldText(
    l10n.networkLoginFieldFolderNumbers,
    l10n.networkLoginFieldFolderNumbersHelper,
  ),
  'email/confirmation/confirmation' => LoginFieldText(
    l10n.networkLoginConfirm,
    l10n.networkLoginFieldConfirmationHelper,
  ),
  _ => null,
};

/// Felder nach `slug/feld-id` für ein ganzes Netz: TeamSpeak fragt im Schritt
/// `de.family-price.teamspeak.credentials` Server, Query-Login und Passwort.
LoginFieldText? _netField(L10n l10n, String key) => switch (key) {
  'teamspeak/server' ||
  'teamspeak/host' ||
  'teamspeak/address' => LoginFieldText(l10n.networkLoginFieldServer),
  'teamspeak/port' => LoginFieldText(l10n.networkLoginFieldPort),
  'teamspeak/query_port' => LoginFieldText(l10n.networkLoginFieldQueryPort),
  'teamspeak/username' => LoginFieldText(l10n.networkLoginFieldQueryLogin),
  'teamspeak/user' ||
  'teamspeak/login' => LoginFieldText(l10n.networkLoginFieldUsername),
  'teamspeak/password' => LoginFieldText(l10n.networkLoginFieldQueryPassword),
  'teamspeak/server_port' => LoginFieldText(l10n.networkLoginFieldVoicePort),
  'teamspeak/server_id' => LoginFieldText(l10n.networkLoginFieldServerId),
  'teamspeak/nickname' ||
  'teamspeak/nick' => LoginFieldText(l10n.networkLoginFieldDisplayName),
  _ => null,
};

/// Häufige englische Feldnamen aller Bridges (klein geschrieben).
String? _fieldName(L10n l10n, String name) => switch (name) {
  'password' => l10n.password,
  'username' => l10n.networkLoginFieldUsername,
  'phone number' => l10n.networkLoginFieldPhoneNumber,
  'email address' || 'email' => l10n.networkLoginFieldEmailAddress,
  'verification code' => l10n.networkLoginFieldVerificationCode,
  'code' => l10n.networkLoginFieldCode,
  'server' => l10n.networkLoginFieldServer,
  'port' => l10n.networkLoginFieldPort,
  _ => null,
};

/// Beschriftung und Hilfetext eines Felds. Ohne Eintrag bleibt der Name der
/// Bridge; ihr Hilfetext auch, außer er ist englisch und die App deutsch.
LoginFieldText loginFieldText(
  L10n l10n,
  String? slug,
  BridgeLoginStep step,
  BridgeLoginField field,
) {
  final known =
      _knownField(l10n, '$slug/${step.stepId}/${field.id}') ??
      _netField(l10n, '$slug/${field.id}');
  final originalHelper = field.description.trim().isEmpty
      ? null
      : field.description.trim();
  if (known != null) {
    return LoginFieldText(
      known.label,
      known.helper ??
          (originalHelper != null && !_hideAsEnglish(l10n, originalHelper)
              ? originalHelper
              : null),
    );
  }
  final name = field.name.trim().isEmpty ? field.id : field.name.trim();
  return LoginFieldText(
    _fieldName(l10n, name.toLowerCase()) ?? name,
    originalHelper != null && _hideAsEnglish(l10n, originalHelper)
        ? null
        : originalHelper,
  );
}

/// Was die App für ein Feld wirklich schickt: Die E-Mail-Bridge erwartet
/// englische Wörter (`yes`, `default`, `cancel`), die App lässt deutsche
/// Eingaben und leere Felder zu.
String loginInputValue(
  String? slug,
  String stepId,
  String fieldId,
  String value,
) {
  final v = value.trim();
  if (slug != 'email') return v;
  final lower = v.toLowerCase();
  if (stepId == 'folder_selection') {
    if (lower.isEmpty ||
        lower == 'standard' ||
        lower == 'posteingang' ||
        lower == 'inbox') {
      return 'default';
    }
    if (lower == 'abbrechen') return 'cancel';
  }
  if (stepId == 'confirmation') {
    if (lower.isEmpty || lower == 'ja' || lower == 'j') return 'yes';
    if (lower == 'nein' || lower == 'n' || lower == 'zurück') return 'no';
    if (lower == 'abbrechen') return 'cancel';
  }
  return v;
}

// ---------------------------------------------------------------------------
// Fehler

/// Fehlertext nach `errcode` der Bridge.
String? _errorByCode(L10n l10n, String? errcode) => switch (errcode) {
  'FI.MAU.BRIDGE.LOGIN_TIMED_OUT' => l10n.networkLoginErrorNotScannedInTime,
  'FI.MAU.BRIDGE.LOGIN_CANCELLED' => l10n.networkLoginErrorCancelled,
  'FI.MAU.WHATSAPP.LOGIN_TIMEOUT' => l10n.networkLoginErrorTimeout,
  'FI.MAU.WHATSAPP.PHONE_NUMBER_TOO_SHORT' =>
    l10n.networkLoginErrorPhoneTooShort,
  'FI.MAU.WHATSAPP.PHONE_NUMBER_NOT_INTERNATIONAL' =>
    l10n.networkLoginErrorPhoneNotInternational,
  'FI.MAU.WHATSAPP.RATE_LIMITED' => l10n.networkLoginErrorWhatsappRateLimited,
  'FI.MAU.SIGNAL.DEVICE_LIMIT_REACHED' =>
    l10n.networkLoginErrorSignalDeviceLimit,
  'FI.MAU.SIGNAL.DEVICE_LINK_CODE_INVALID' => l10n.networkLoginErrorCodeInvalid,
  'FI.MAU.SIGNAL.DEVICE_LINK_RATE_LIMITED' =>
    l10n.networkLoginErrorSignalRateLimited,
  'FI.MAU.SIGNAL.DEVICE_LINK_REJECTED' => l10n.networkLoginErrorSignalRejected,
  'FI.MAU.SIGNAL.DEVICE_LINK_MISSING_CAPABILITY' =>
    l10n.networkLoginErrorSignalRejectedLater,
  _ => null,
};

/// Teile englischer Fehlertexte der Bridges (klein geschrieben) → eigener
/// Text. Die erste passende Zeile gewinnt, also Genaueres zuerst.
List<(String, String)> _errorTexts(L10n l10n) => [
  (
    'you need to use an **app password',
    l10n.networkLoginErrorAppPasswordNeeded,
  ),
  ('authenticationfailed', l10n.networkLoginErrorCheckAddressAndPassword),
  ('authentication failed', l10n.networkLoginErrorCheckCredentials),
  ('invalidpassword', l10n.networkLoginErrorWrongUsernameOrPassword),
  ('invalid password', l10n.networkLoginErrorWrongUsernameOrPassword),
  ('invalid credentials', l10n.networkLoginErrorWrongCredentials),
  ('email address is required', l10n.networkLoginErrorEmailRequired),
  (
    'username and password are required',
    l10n.networkLoginErrorBothFieldsRequired,
  ),
  ('password is required', l10n.networkLoginErrorPasswordRequired),
  ('invalid email format', l10n.networkLoginErrorInvalidEmail),
  (
    'does not match the email you entered',
    l10n.networkLoginErrorOtherGoogleAccount,
  ),
  ('login cancelled by user', l10n.networkLoginErrorCancelled),
  (
    'steam bridge service is not connected',
    l10n.networkLoginErrorSteamBridgeUnreachable,
  ),
  ('confirmation timed out', l10n.networkLoginErrorSteamConfirmationExpired),
  ('confirmation expired', l10n.networkLoginErrorSteamConfirmationExpired),
  ('qr code expired', l10n.networkLoginErrorQrExpired),
  ('qr authentication timed out', l10n.networkLoginErrorQrExpired),
  ('steam login timed out', l10n.networkLoginErrorSteamTimedOut),
  ('connection failed', l10n.networkLoginErrorNoMailServer),
];

/// Fehlertext für [error] in der Sprache der App; ohne passenden Eintrag der
/// bisherige.
String loginErrorText(L10n l10n, Object error) {
  if (error is ProvisioningException) {
    final byCode = _errorByCode(l10n, error.errcode);
    if (byCode != null) return byCode;
    final text = error.error?.toLowerCase() ?? '';
    for (final (part, own) in _errorTexts(l10n)) {
      if (text.contains(part)) return own;
    }
  }
  if (error is LocalizedError) return error.message(l10n);
  return '$error';
}

// ---------------------------------------------------------------------------
// Markdown in einer Zeile

/// Ein Stück Text mit Auszeichnung, aus `**fett**` und `` `Code` ``.
class InlinePiece {
  final String text;
  final bool bold;
  final bool code;
  const InlinePiece(this.text, {this.bold = false, this.code = false});

  @override
  bool operator ==(Object other) =>
      other is InlinePiece &&
      other.text == text &&
      other.bold == bold &&
      other.code == code;

  @override
  int get hashCode => Object.hash(text, bold, code);

  @override
  String toString() => bold
      ? '**$text**'
      : code
      ? '`$text`'
      : text;
}

final _inline = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');

/// Zerlegt eine Zeile Markdown in Stücke; einzelne `*` (kursiv) fallen weg.
List<InlinePiece> inlineMarkdown(String text) {
  final pieces = <InlinePiece>[];
  var pos = 0;
  void plain(String s) {
    final t = s.replaceAll(RegExp(r'(?<!\w)\*|\*(?!\w)'), '');
    if (t.isNotEmpty) pieces.add(InlinePiece(t));
  }

  for (final m in _inline.allMatches(text)) {
    plain(text.substring(pos, m.start));
    if (m.group(1) != null) {
      pieces.add(InlinePiece(m.group(1)!, bold: true));
    } else {
      pieces.add(InlinePiece(m.group(2)!, code: true));
    }
    pos = m.end;
  }
  plain(text.substring(pos));
  return pieces;
}

String _stripMarkdown(String s) =>
    inlineMarkdown(s).map((p) => p.text).join().trim();

/// Grob: enthält der Text typische englische Wörter und keine Umlaute?
bool _looksEnglish(String s) {
  if (RegExp('[äöüÄÖÜß„]').hasMatch(s)) return false;
  return RegExp(
    r'\b(the|your|you|with|and|of|for|enter|scan|use|from|please)\b',
    caseSensitive: false,
  ).hasMatch(s);
}
