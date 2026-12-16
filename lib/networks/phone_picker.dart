import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/contacts/contact_book.dart';
import 'package:fluffychat/contacts/contact_index.dart';
import 'package:fluffychat/contacts/contact_merges.dart';
import 'package:fluffychat/contacts/contact_widgets.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/adaptive_bottom_sheet.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:url_launcher/url_launcher.dart';

/// Anrufen oder SMS über das Telefon, mit Person: Auf dem iPhone öffnet keine
/// Adresse die Apps Telefon und Nachrichten ohne Nummer (tel: zeigt nur eine
/// leere Rückfrage, sms: legt eine neue SMS an). Also erst die Person wählen,
/// dann ruft tel:+… an und sms:+… öffnet das Gespräch mit ihr.
enum PhoneAction {
  call('tel', Icons.call_outlined),
  sms('sms', Icons.sms_outlined);

  final String scheme;
  final IconData icon;

  const PhoneAction(this.scheme, this.icon);

  /// „SMS“ heißt in beiden Sprachen so.
  String title(L10n l10n) => switch (this) {
    call => l10n.networkPhoneCall,
    sms => 'SMS',
  };
}

Future<void> showPhonePicker(BuildContext context, PhoneAction action) =>
    showAdaptiveBottomSheet<void>(
      context: context,
      builder: (context) => _PhonePicker(action),
    );

/// Eine Nummer einer Person, wie sie die Liste zeigt.
class _Number {
  final ContactPerson person;
  final String label;
  final String number;

  _Number(this.person, this.label, this.number);

  /// Die letzten neun Ziffern: +49 171 … und 0171 … sind dieselbe Nummer.
  String get key {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    return digits.length > 9 ? digits.substring(digits.length - 9) : digits;
  }
}

/// Zuletzt gewählte Nummern (Schlüssel wie [_Number.key]), neueste zuerst.
const _recentKey = 'com.deltastone.chat.phone_picker.recent';
const _recentMax = 8;

class _PhonePicker extends StatefulWidget {
  final PhoneAction action;

  const _PhonePicker(this.action);

  @override
  State<_PhonePicker> createState() => _PhonePickerState();
}

class _PhonePickerState extends State<_PhonePicker> {
  List<_Number>? _numbers;
  ContactBookProblem? _hint;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final client = Matrix.of(context).client;
    final load = await ContactBook.load();
    if (!mounted) return;
    final index = buildContactIndex(
      client,
      load.entries,
      ContactMerges.of(client),
    );
    final numbers = <_Number>[];
    for (final person in index.people) {
      final seen = <String>{};
      void add(String label, String raw) {
        final number = raw.replaceAll(RegExp(r'[^\d+*#]'), '');
        final n = _Number(person, label, number);
        if (n.key.isNotEmpty && seen.add(n.key)) numbers.add(n);
      }

      for (final phone in person.phones) {
        add(phone.label, phone.value);
      }
      for (final chat in person.chats) {
        final digits = directChatPhoneDigits(chat.room);
        if (digits != null) add('', '+$digits');
      }
    }
    setState(() {
      _numbers = numbers;
      _hint = load.problem;
    });
  }

  List<String> get _recent =>
      AppSettings.store.getStringList(_recentKey) ?? const [];

  Future<void> _pick(_Number n) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = L10n.of(context);
    final recent = [n.key, ..._recent.where((k) => k != n.key)];
    await AppSettings.store.setStringList(
      _recentKey,
      recent.take(_recentMax).toList(),
    );
    final uri = Uri(scheme: widget.action.scheme, path: n.number);
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } catch (e, s) {
      Logs().w('$uri ließ sich nicht öffnen', e, s);
    }
    if (ok) {
      navigator.pop();
    } else {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.networkCouldNotOpen(n.number))),
      );
    }
  }

  bool _matches(_Number n) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = q.replaceAll(RegExp(r'\D'), '');
    return n.person.name.toLowerCase().contains(q) ||
        (digits.length >= 3 &&
            n.number.replaceAll(RegExp(r'\D'), '').contains(digits));
  }

  @override
  Widget build(BuildContext context) {
    final numbers = _numbers;
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final List<_Number> recent;
    final List<_Number> all;
    if (numbers == null) {
      recent = all = const [];
    } else {
      final byKey = {for (final n in numbers) n.key: n};
      recent = _query.isEmpty ? [for (final k in _recent) ?byKey[k]] : const [];
      all = numbers.where(_matches).toList()
        ..sort((a, b) => a.person.sortKey.compareTo(b.person.sortKey));
    }
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(widget.action.title(l10n)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: l10n.networkPhoneSearchHint,
                prefixIcon: const Icon(Icons.search),
                filled: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(99),
                  borderSide: BorderSide.none,
                ),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            // Messenger: Kreisel blendet in die Liste über.
            child: MotionFade(
              animateSize: false,
              child: numbers == null
                  ? const Center(
                      key: ValueKey('loading'),
                      child: CircularProgressIndicator.adaptive(),
                    )
                  : ListView(
                      key: const ValueKey('list'),
                      children: [
                        if (_hint != null)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(_hint!.message(l10n)),
                          ),
                        if (recent.isNotEmpty) ...[
                          _header(theme, l10n.stickerRecent),
                          for (final n in recent) _tile(n),
                          _header(theme, l10n.all),
                        ],
                        for (final n in all) _tile(n),
                        if (all.isEmpty && _hint == null)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(l10n.networkPhoneNoNumber),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.primary,
      ),
    ),
  );

  Widget _tile(_Number n) => ListTile(
    leading: PersonAvatar(n.person, size: 40),
    title: Text(n.person.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(n.label.isEmpty ? n.number : '${n.label} · ${n.number}'),
    trailing: Icon(widget.action.icon),
    onTap: () => _pick(n),
  );
}
