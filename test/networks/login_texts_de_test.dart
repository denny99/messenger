import 'package:fluffychat/networks/login_texts_de.dart';
import 'package:fluffychat/networks/provisioning.dart';
import 'package:flutter_test/flutter_test.dart';

BridgeLoginStep _step(
  String stepId, {
  String instructions = '',
  LoginStepType type = LoginStepType.userInput,
  LoginDisplayType display = LoginDisplayType.unknown,
}) => BridgeLoginStep(
  loginId: 'l1',
  type: type,
  stepId: stepId,
  instructions: instructions,
  displayType: display,
);

// Auszug aus matrimail `buildLoginInstructions`.
const _matrimailLogin = '''**Matrimail Login**

📧 **Please enter your email credentials using the form fields below.**

**Important Notes:**
• For Gmail/Yahoo/Outlook: Use an **App Password** (not your regular password)
• The bridge will automatically detect your email provider settings

**Need help?** Use `!matrimail help` for more information.''';

void main() {
  group('Anmeldewege', () {
    test('bekannte Wege deutsch, mit Beschreibung', () {
      const flow = BridgeLoginFlow(
        id: 'email-password',
        name: 'Email + App Password',
        description: 'IMAP login with an email address and an app password',
      );
      expect(loginFlowName('email', flow), 'Postfach mit Passwort');
      expect(loginFlowDescription('email', flow), isNotNull);
      expect(
        loginFlowDescription('email', flow),
        isNot(contains('IMAP login')),
      );
    });

    test('Telegram-QR über die allgemeine Tabelle', () {
      const flow = BridgeLoginFlow(id: 'qr', name: 'QR code');
      expect(loginFlowName('telegram', flow), 'QR-Code scannen');
    });

    test('unbekannt: Name der Bridge, englische Beschreibung fällt weg', () {
      const flow = BridgeLoginFlow(
        id: 'cookies',
        name: 'Browser cookies',
        description: 'Log in with your browser cookies',
      );
      expect(loginFlowName('x', flow), 'Browser cookies');
      expect(loginFlowDescription('x', flow), isNull);
      const german = BridgeLoginFlow(
        id: 'query',
        name: 'ServerQuery',
        description: 'Mit dem Query-Login aus der Config der Bridge verbinden',
      );
      expect(loginFlowName('teamspeak', german), 'ServerQuery');
      expect(loginFlowDescription('teamspeak', german), german.description);
    });
  });

  group('Schritte', () {
    test('Mail-Anmeldung: kurzer Hauptsatz, App-Passwort als Hilfe', () {
      final t = loginStepText(
        'email',
        _step('credentials', instructions: _matrimailLogin),
      );
      expect(t.lead, startsWith('Gib deine E-Mail-Adresse und dein Passwort'));
      expect(t.helpTitle, 'App-Passwort erstellen');
      expect(t.help.first, startsWith('Gmail:'));
      expect(t.button, 'Anmelden');
      expect('${t.lead}${t.help}', isNot(contains('!matrimail')));
    });

    test('WhatsApp-QR', () {
      final t = loginStepText(
        'whatsapp',
        _step(
          'fi.mau.whatsapp.login.qr',
          instructions:
              'Scan the QR code with the WhatsApp mobile app to log in',
          type: LoginStepType.displayAndWait,
          display: LoginDisplayType.qr,
        ),
      );
      expect(t.lead, contains('Verknüpfte Geräte'));
    });

    test('unbekannter QR-Schritt nimmt den Hinweis des Netzes', () {
      final t = loginStepText(
        'telegram',
        _step(
          'fi.mau.telegram.qr',
          instructions: 'Scan the code',
          type: LoginStepType.displayAndWait,
          display: LoginDisplayType.qr,
        ),
        qrHint: 'In Telegram scannen.',
      );
      expect(t.lead, 'In Telegram scannen.');
    });

    test('Steam: falscher Code zeigt Problem', () {
      final t = loginStepText(
        'steam',
        _step(
          'guard_code',
          instructions: 'Incorrect SteamGuard code. Please try again.',
        ),
      );
      expect(t.problem, 'Der Code stimmt nicht. Bitte noch einmal.');
      expect(t.lead, contains('Steam-Guard-Code'));
    });

    test('Mail-Ordnerwahl behält die Ordnerliste', () {
      const prompt =
          '✅ Connected to **Strato** successfully!\n\n'
          '📁 **Choose which folders or labels to monitor:**\n\n'
          '**Standard Folders:**\n'
          '  1. 📥 INBOX\n'
          '  2. 📤 Sent\n'
          '\n━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
          'Reply with folder number(s) separated by commas.\n';
      final ok = loginStepText(
        'email',
        _step('folder_selection', instructions: prompt),
      );
      expect(ok.problem, isNull);
      expect(ok.items, const [
        LoginListLine('Ordner', header: true),
        LoginListLine('1. 📥 INBOX'),
        LoginListLine('2. 📤 Sent'),
      ]);
      final wrong = loginStepText(
        'email',
        _step(
          'folder_selection',
          instructions: '❌ Invalid input: `x` is not a number.\n\n$prompt',
        ),
      );
      expect(wrong.problem, isNotNull);
      expect(wrong.items, hasLength(3));
    });

    test('Mail-Bestätigung zeigt die gewählten Ordner', () {
      final t = loginStepText(
        'email',
        _step(
          'confirmation',
          instructions:
              '📋 **Please confirm your selection:**\n\nYou selected:\n'
              '  • 📥 **INBOX**\n\nType `yes` to confirm or `no` to go back.',
        ),
      );
      expect(t.items, const [LoginListLine('📥 INBOX')]);
      expect(t.button, 'Bestätigen');
    });

    test('unbekannt: Original ohne Überschrift und Bot-Befehle', () {
      final t = loginStepText(
        'x',
        _step('unknown', instructions: _matrimailLogin),
      );
      expect(
        t.lead,
        '📧 **Please enter your email credentials using the form fields below.**',
      );
      expect(t.help, [
        '**Important Notes:**',
        'For Gmail/Yahoo/Outlook: Use an **App Password** (not your regular '
            'password)',
        'The bridge will automatically detect your email provider settings',
      ]);
    });

    test('leere Anleitung bleibt leer', () {
      expect(loginStepText('x', _step('a')).lead, '');
    });
  });

  group('Felder', () {
    final step = _step('credentials');
    test('Mail-Felder deutsch, englischer Hilfetext fällt weg', () {
      const field = BridgeLoginField(
        type: 'password',
        id: 'password',
        name: 'Password',
        description: 'Your email password or App Password',
      );
      final t = loginFieldText('email', step, field);
      expect(t.label, 'Passwort oder App-Passwort');
      expect(t.helper, isNull);
    });

    test('TeamSpeak nach Feld-id, deutscher Hilfetext bleibt', () {
      const field = BridgeLoginField(
        type: 'username',
        id: 'host',
        name: 'Host',
        description: 'Adresse des Servers',
      );
      final t = loginFieldText('teamspeak', _step('neu'), field);
      expect(t.label, 'Server');
      expect(t.helper, 'Adresse des Servers');
    });

    test('unbekannt: Name der Bridge, häufige Namen übersetzt', () {
      const custom = BridgeLoginField(
        type: 'url',
        id: 'url',
        name: 'Home-Assistant-Adresse',
        description: '„-“ schicken für http://ha:8123',
      );
      final t = loginFieldText('zuhause', step, custom);
      expect(t.label, 'Home-Assistant-Adresse');
      expect(t.helper, custom.description);
      const pw = BridgeLoginField(type: 'password', id: 'pw', name: 'Password');
      expect(loginFieldText('x', step, pw).label, 'Passwort');
      const bare = BridgeLoginField(type: 'username', id: 'login_name');
      expect(loginFieldText('x', step, bare).label, 'login_name');
    });
  });

  group('Eingaben', () {
    test('Mail: deutsche Wörter und leere Felder', () {
      expect(
        loginInputValue('email', 'confirmation', 'confirmation', ''),
        'yes',
      );
      expect(
        loginInputValue('email', 'confirmation', 'confirmation', 'Nein'),
        'no',
      );
      expect(
        loginInputValue('email', 'folder_selection', 'folder_selection', ' '),
        'default',
      );
      expect(
        loginInputValue('email', 'folder_selection', 'folder_selection', '1,3'),
        '1,3',
      );
    });

    test('andere Netze unverändert (nur getrimmt)', () {
      expect(loginInputValue('steam', 'password', 'username', ' ja '), 'ja');
    });
  });

  group('Fehler', () {
    test('bekannter Fehlercode', () {
      expect(
        loginErrorText(
          const ProvisioningException(
            400,
            errcode: 'FI.MAU.WHATSAPP.PHONE_NUMBER_NOT_INTERNATIONAL',
            error: 'Phone number must be in international format',
          ),
        ),
        contains('Ländervorwahl'),
      );
    });

    test('bekannter englischer Text', () {
      expect(
        loginErrorText(
          const ProvisioningException(
            500,
            errcode: 'M_UNKNOWN',
            error: 'Failed to submit input: email address is required',
          ),
        ),
        'Bitte die E-Mail-Adresse eingeben.',
      );
    });

    test('unbekannt: wie bisher', () {
      const e = ProvisioningException(500, errcode: 'M_X', error: 'Boom');
      expect(loginErrorText(e), 'Boom');
      expect(
        loginErrorText(
          const ProvisioningException(403, errcode: 'M_FORBIDDEN'),
        ),
        'Keine Berechtigung bei der Bridge',
      );
      expect(loginErrorText(StateError('x')), 'Bad state: x');
    });
  });

  test('Markdown in einer Zeile', () {
    expect(inlineMarkdown('Use an **App Password** or `!x` *now*'), const [
      InlinePiece('Use an '),
      InlinePiece('App Password', bold: true),
      InlinePiece(' or '),
      InlinePiece('!x', code: true),
      InlinePiece(' now'),
    ]);
  });
}
