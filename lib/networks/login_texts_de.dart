import 'provisioning.dart';

/// Deutsche, kurze Texte für die Anmeldung über die Provisioning-API.
///
/// Die Bridges schicken ihre Anleitungen auf Englisch und für den Bot-Chat
/// geschrieben (Überschriften, Emoji, `!bot help`). Die App übersetzt sie
/// hier anhand von Netz ([slug] aus `NetworkSpec`), Anmeldeweg, `step_id` und
/// Feld-`id`. Alles Unbekannte bleibt beim Original der Bridge, nur von
/// Bot-Befehlen und Trennlinien befreit und in Hauptsatz und Hilfe geteilt.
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

  const LoginStepText({
    this.lead = '',
    this.items = const [],
    this.help = const [],
    this.helpTitle = 'Hilfe',
    this.problem,
    this.button = 'Weiter',
  });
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

// ---------------------------------------------------------------------------
// Anmeldewege

const _flowNames = <String, (String, String)>{
  'whatsapp/qr': ('QR-Code scannen', 'Mit WhatsApp auf dem Handy scannen.'),
  'whatsapp/phone': (
    'Kopplungscode per Telefonnummer',
    'Nummer eingeben, dann den Code in WhatsApp eintippen.',
  ),
  'signal/qr': ('QR-Code scannen', 'Mit Signal auf dem Handy scannen.'),
  'steam/password': (
    'Benutzername und Passwort',
    'Mit deinem Steam-Konto anmelden.',
  ),
  'steam/qr': ('QR-Code scannen', 'Mit der Steam-App auf dem Handy scannen.'),
  'email/email-password': (
    'Postfach mit Passwort',
    'Für Strato, GMX, Outlook und andere (IMAP).',
  ),
  'email/email-oauth-gmail': (
    'Gmail mit Google-Anmeldung',
    'Bei Google anmelden, ohne App-Passwort.',
  ),
  'zuhause/ha': ('Home Assistant', 'Adresse und Zugriffstoken.'),
};

/// Für Netze ohne eigenen Eintrag (Telegram und neue Bridges).
const _genericFlowNames = <String, String>{
  'qr': 'QR-Code scannen',
  'phone': 'Mit Telefonnummer',
  'password': 'Benutzername und Passwort',
};

/// Deutscher Name des Anmeldewegs [flow]; sonst der der Bridge.
String loginFlowName(String? slug, BridgeLoginFlow flow) =>
    _flowNames['$slug/${flow.id}']?.$1 ??
    _genericFlowNames[flow.id] ??
    (flow.name.isEmpty ? flow.id : flow.name);

/// Kurze Beschreibung des Anmeldewegs; null, wenn es keine deutsche gibt
/// und die der Bridge englisch wäre.
String? loginFlowDescription(String? slug, BridgeLoginFlow flow) {
  final known = _flowNames['$slug/${flow.id}'];
  if (known != null) return known.$2;
  final d = flow.description.trim();
  if (d.isEmpty || _looksEnglish(d)) return null;
  return d;
}

// ---------------------------------------------------------------------------
// Schritte

const _appPasswordHelp = [
  'Gmail: Google-Konto → Sicherheit → Bestätigung in zwei Schritten → App-Passwörter',
  'Outlook: Microsoft-Konto → Sicherheit → Erweiterte Sicherheitsoptionen → App-Kennwörter',
  'Yahoo: Kontoinformationen → Kontosicherheit → App-Passwort erstellen',
  'iCloud: appleid.apple.com → Anmeldung und Sicherheit → App-spezifische Passwörter',
  'Strato, GMX, web.de und andere: das normale Passwort. Die Server findet die Bridge selbst.',
];

const _steps = <String, LoginStepText>{
  // WhatsApp
  'whatsapp/fi.mau.whatsapp.login.qr': LoginStepText(
    lead:
        'Öffne WhatsApp → Einstellungen → Verknüpfte Geräte → Gerät hinzufügen und scanne den Code.',
  ),
  'whatsapp/fi.mau.whatsapp.login.phone': LoginStepText(
    lead: 'Gib deine WhatsApp-Nummer mit Ländervorwahl ein.',
    button: 'Code anfordern',
  ),
  'whatsapp/fi.mau.whatsapp.login.code': LoginStepText(
    lead:
        'Tippe in WhatsApp auf die Meldung „Neues Gerät verknüpfen“ und gib diesen Code ein.',
    help: [
      'Keine Meldung? WhatsApp → Einstellungen → Verknüpfte Geräte → Gerät hinzufügen → „Stattdessen mit Telefonnummer verknüpfen“.',
    ],
  ),
  // Signal
  'signal/fi.mau.signal.login.qr': LoginStepText(
    lead:
        'Öffne Signal → Einstellungen → Verknüpfte Geräte → Neues Gerät verknüpfen und scanne den Code.',
  ),
  // Steam
  'steam/password': LoginStepText(
    lead: 'Melde dich mit deinem Steam-Konto an.',
    button: 'Anmelden',
  ),
  'steam/guard_code': LoginStepText(
    lead: 'Gib den Steam-Guard-Code aus der Steam-App ein.',
  ),
  'steam/email_code': LoginStepText(
    lead: 'Steam hat dir einen Code per E-Mail geschickt. Gib ihn hier ein.',
  ),
  'steam/device_confirmation': LoginStepText(
    lead: 'Öffne die Steam-App und bestätige dort die Anmeldung.',
  ),
  'steam/qr_display': LoginStepText(
    lead:
        'Öffne die Steam-App, tippe unten auf das Schild (Steam Guard) und scanne den Code.',
  ),
  // E-Mail (matrimail)
  'email/credentials': LoginStepText(
    lead:
        'Gib deine E-Mail-Adresse und dein Passwort ein. Bei Gmail, Outlook, Yahoo und iCloud brauchst du ein App-Passwort.',
    help: _appPasswordHelp,
    helpTitle: 'App-Passwort erstellen',
    button: 'Anmelden',
  ),
  'email/oauth_email': LoginStepText(
    lead: 'Gib deine Gmail-Adresse ein. Danach meldest du dich bei Google an.',
    help: [
      'Zugriffsart leer lassen: Die App liest und sendet über die Gmail-API und bleibt angemeldet.',
      '„full“ nur, wenn die Gmail-API gesperrt ist: dann IMAP, und die Anmeldung läuft alle 7 Tage ab.',
    ],
  ),
  'email/oauth_wait': LoginStepText(
    lead: 'Melde dich bei Google an und erlaube den Zugriff.',
  ),
  'email/folder_selection': LoginStepText(
    lead: 'Verbunden. Welche Ordner sollen in der App erscheinen?',
  ),
  'email/confirmation': LoginStepText(
    lead: 'Diese Ordner erscheinen in der App:',
    button: 'Bestätigen',
  ),
  // Zuhause: schon deutsch, nur kürzer.
  'zuhause/de.family-price.zuhause.input': LoginStepText(
    lead: 'Adresse von Home Assistant und ein langlebiges Zugriffstoken.',
    button: 'Verbinden',
  ),
};

final _numbered = RegExp(r'^\s*(\d+)\.\s+(.*)$');
final _bullet = RegExp(r'^\s*[•\-*]\s+(.*)$');

/// Text für [step] von Netz [slug]. [qrHint] ist der Hinweis aus
/// `NetworkSpec` für QR-Schritte ohne eigenen Eintrag.
LoginStepText loginStepText(
  String? slug,
  BridgeLoginStep step, {
  String? qrHint,
}) {
  final known = _steps['$slug/${step.stepId}'];
  final original = step.instructions.trim();
  if (known != null) {
    return switch ('$slug/${step.stepId}') {
      'email/folder_selection' => LoginStepText(
        lead: known.lead,
        items: _folderLines(original),
        problem: original.startsWith('✅')
            ? null
            : 'Bitte Nummern aus der Liste nehmen, z. B. 1 oder 1,3.',
        button: known.button,
      ),
      'email/confirmation' => LoginStepText(
        lead: known.lead,
        items: [
          for (final line in original.split('\n'))
            if (_bullet.firstMatch(line) case final m?)
              LoginListLine(_stripMarkdown(m.group(1)!)),
        ],
        problem: original.startsWith('📋')
            ? null
            : 'Leer lassen zum Bestätigen oder „nein“ zum Ändern.',
        button: known.button,
      ),
      'steam/guard_code' ||
      'steam/email_code' when original.startsWith('Incorrect') => LoginStepText(
        lead: known.lead,
        problem: 'Der Code stimmt nicht. Bitte noch einmal.',
        button: known.button,
      ),
      'email/oauth_wait' when original.startsWith('⏳') => const LoginStepText(
        lead: 'Wartet noch auf die Freigabe bei Google.',
      ),
      _ => known,
    };
  }
  if (step.type == LoginStepType.displayAndWait &&
      step.displayType == LoginDisplayType.qr &&
      qrHint != null) {
    return LoginStepText(lead: qrHint);
  }
  return fallbackStepText(original);
}

/// Unbekannte Anleitung der Bridge: ohne Bot-Befehle, Code-Blöcke und
/// Trennlinien; der erste richtige Absatz wird zum Hauptsatz, der Rest zur
/// eingeklappten Hilfe.
LoginStepText fallbackStepText(String markdown) {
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
  if (blocks.isEmpty) return const LoginStepText();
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
  return LoginStepText(lead: lead, help: help);
}

List<LoginListLine> _folderLines(String instructions) {
  const headers = {
    'Standard Folders:': 'Ordner',
    'Labels/Custom Folders:': 'Labels und eigene Ordner',
    'System Folders:': 'Systemordner (meist nicht nötig)',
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

const _fields = <String, LoginFieldText>{
  'whatsapp/fi.mau.whatsapp.login.phone/phone_number': LoginFieldText(
    'Telefonnummer',
    'Mit Ländervorwahl, z. B. +49 170 1234567',
  ),
  'steam/password/username': LoginFieldText(
    'Steam-Benutzername',
    'Der Kontoname, nicht der Anzeigename',
  ),
  'steam/password/password': LoginFieldText('Passwort'),
  'steam/guard_code/guard_code': LoginFieldText('Steam-Guard-Code'),
  'steam/email_code/email_code': LoginFieldText('Code aus der E-Mail'),
  'email/credentials/email': LoginFieldText('E-Mail-Adresse'),
  'email/credentials/password': LoginFieldText('Passwort oder App-Passwort'),
  'email/oauth_email/email': LoginFieldText('Gmail-Adresse'),
  'email/oauth_email/scope_mode': LoginFieldText(
    'Zugriffsart (optional)',
    'Leer lassen; „full“ nur für IMAP',
  ),
  'email/folder_selection/folder_selection': LoginFieldText(
    'Ordner-Nummern',
    'Mit Komma, z. B. 1,3. Leer lassen: nur der Posteingang.',
  ),
  'email/confirmation/confirmation': LoginFieldText(
    'Bestätigen',
    'Leer lassen zum Bestätigen, „nein“ zum Ändern',
  ),
};

/// Felder nach `id` für ein ganzes Netz: TeamSpeak fragt im Schritt
/// `de.family-price.teamspeak.credentials` Server, Query-Login und Passwort.
const _netFields = <String, LoginFieldText>{
  'teamspeak/server': LoginFieldText('Server'),
  'teamspeak/host': LoginFieldText('Server'),
  'teamspeak/address': LoginFieldText('Server'),
  'teamspeak/port': LoginFieldText('Port'),
  'teamspeak/query_port': LoginFieldText('Query-Port'),
  'teamspeak/username': LoginFieldText('Query-Login'),
  'teamspeak/user': LoginFieldText('Benutzername'),
  'teamspeak/login': LoginFieldText('Benutzername'),
  'teamspeak/password': LoginFieldText('Query-Passwort'),
  'teamspeak/server_port': LoginFieldText('Sprach-Port'),
  'teamspeak/server_id': LoginFieldText('Server-ID'),
  'teamspeak/nickname': LoginFieldText('Anzeigename'),
  'teamspeak/nick': LoginFieldText('Anzeigename'),
};

/// Häufige englische Feldnamen aller Bridges.
const _fieldNames = <String, String>{
  'password': 'Passwort',
  'username': 'Benutzername',
  'phone number': 'Telefonnummer',
  'email address': 'E-Mail-Adresse',
  'email': 'E-Mail-Adresse',
  'verification code': 'Bestätigungscode',
  'code': 'Code',
  'server': 'Server',
  'port': 'Port',
};

/// Beschriftung und Hilfetext eines Felds. Ohne Eintrag bleibt der Name der
/// Bridge; ihr Hilfetext nur, wenn er nicht englisch ist.
LoginFieldText loginFieldText(
  String? slug,
  BridgeLoginStep step,
  BridgeLoginField field,
) {
  final known =
      _fields['$slug/${step.stepId}/${field.id}'] ??
      _netFields['$slug/${field.id}'];
  final originalHelper = field.description.trim().isEmpty
      ? null
      : field.description.trim();
  if (known != null) {
    return LoginFieldText(
      known.label,
      known.helper ??
          (originalHelper != null && !_looksEnglish(originalHelper)
              ? originalHelper
              : null),
    );
  }
  final name = field.name.trim().isEmpty ? field.id : field.name.trim();
  return LoginFieldText(
    _fieldNames[name.toLowerCase()] ?? name,
    originalHelper != null && _looksEnglish(originalHelper)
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

const _errorCodes = <String, String>{
  'FI.MAU.BRIDGE.LOGIN_TIMED_OUT':
      'Der Code wurde nicht rechtzeitig gescannt. Bitte neu beginnen.',
  'FI.MAU.BRIDGE.LOGIN_CANCELLED': 'Die Anmeldung wurde abgebrochen.',
  'FI.MAU.WHATSAPP.LOGIN_TIMEOUT': 'Zeit abgelaufen. Bitte neu beginnen.',
  'FI.MAU.WHATSAPP.PHONE_NUMBER_TOO_SHORT': 'Die Telefonnummer ist zu kurz.',
  'FI.MAU.WHATSAPP.PHONE_NUMBER_NOT_INTERNATIONAL':
      'Bitte die Nummer mit Ländervorwahl eingeben, z. B. +49 …',
  'FI.MAU.WHATSAPP.RATE_LIMITED':
      'WhatsApp lässt gerade keine Anmeldung zu. Bitte später erneut.',
  'FI.MAU.SIGNAL.DEVICE_LIMIT_REACHED':
      'Signal hat schon die Höchstzahl verknüpfter Geräte. Entferne eins in '
      'Signal und versuch es erneut.',
  'FI.MAU.SIGNAL.DEVICE_LINK_CODE_INVALID':
      'Der Code war ungültig oder schon benutzt. Bitte neu beginnen.',
  'FI.MAU.SIGNAL.DEVICE_LINK_RATE_LIMITED':
      'Signal lässt gerade keine Anmeldung zu. Warte ein paar Minuten.',
  'FI.MAU.SIGNAL.DEVICE_LINK_REJECTED': 'Signal hat das Verknüpfen abgelehnt.',
  'FI.MAU.SIGNAL.DEVICE_LINK_MISSING_CAPABILITY':
      'Signal hat das Verknüpfen abgelehnt. Bitte später erneut.',
};

/// Teile englischer Fehlertexte (klein geschrieben) → deutscher Text. Die
/// erste passende Zeile gewinnt, also Genaueres zuerst.
const _errorTexts = <(String, String)>[
  (
    'you need to use an **app password',
    'Anmeldung abgelehnt. Bei diesem Anbieter brauchst du ein App-Passwort '
        'statt des normalen Passworts.',
  ),
  (
    'authenticationfailed',
    'Anmeldung abgelehnt. Stimmen Adresse und Passwort?',
  ),
  ('authentication failed', 'Anmeldung abgelehnt. Stimmen die Zugangsdaten?'),
  ('invalidpassword', 'Benutzername oder Passwort stimmt nicht.'),
  ('invalid password', 'Benutzername oder Passwort stimmt nicht.'),
  ('invalid credentials', 'Die Zugangsdaten stimmen nicht.'),
  ('email address is required', 'Bitte die E-Mail-Adresse eingeben.'),
  ('username and password are required', 'Bitte beide Felder ausfüllen.'),
  ('password is required', 'Bitte das Passwort eingeben.'),
  ('invalid email format', 'Die E-Mail-Adresse stimmt so nicht.'),
  (
    'does not match the email you entered',
    'Bei Google war ein anderes Konto angemeldet. Bitte neu beginnen.',
  ),
  ('login cancelled by user', 'Die Anmeldung wurde abgebrochen.'),
  (
    'steam bridge service is not connected',
    'Die Steam-Bridge ist gerade nicht erreichbar.',
  ),
  (
    'confirmation timed out',
    'Die Bestätigung in der Steam-App ist abgelaufen. Bitte neu beginnen.',
  ),
  (
    'confirmation expired',
    'Die Bestätigung in der Steam-App ist abgelaufen. Bitte neu beginnen.',
  ),
  ('qr code expired', 'Der QR-Code ist abgelaufen. Bitte neu beginnen.'),
  (
    'qr authentication timed out',
    'Der QR-Code ist abgelaufen. Bitte neu beginnen.',
  ),
  (
    'steam login timed out',
    'Steam hat nicht rechtzeitig geantwortet. Bitte noch einmal.',
  ),
  ('connection failed', 'Keine Verbindung zum Mailserver.'),
];

/// Deutscher Fehlertext für [error]; ohne passenden Eintrag der bisherige.
String loginErrorText(Object error) {
  if (error is ProvisioningException) {
    final byCode = _errorCodes[error.errcode];
    if (byCode != null) return byCode;
    final text = error.error?.toLowerCase() ?? '';
    for (final (part, german) in _errorTexts) {
      if (text.contains(part)) return german;
    }
  }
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
