import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/matrix.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'contact_book.dart';
import 'contact_index.dart';
import 'contact_merges.dart';
import 'contact_names.dart';
import 'contact_widgets.dart';

/// Vorschläge zum Zusammenführen: Personen mit gleichem Namen, die die App
/// nicht von selbst verbindet, weil der Name allein kein Beweis ist.
///
/// „Zusammenführen“ legt eine Gruppe in den Account-Daten an, „Nicht dieselbe
/// Person“ ein abgelehntes Paar; beides gilt auf allen Geräten, und
/// abgelehnte Vorschläge kommen nie wieder.
class ContactSuggestionsPage extends StatefulWidget {
  const ContactSuggestionsPage({super.key});

  @override
  State<ContactSuggestionsPage> createState() => _ContactSuggestionsPageState();
}

class _ContactSuggestionsPageState extends State<ContactSuggestionsPage> {
  late final Client _client;
  List<ContactBookEntry> _book = const [];
  List<List<ContactPerson>> _suggestions = const [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _client = Matrix.of(context).client;
    _rebuild();
    ContactBook.load().then((load) {
      if (!mounted) return;
      setState(() {
        _book = load.entries;
        _loading = false;
        _rebuild();
      });
    });
  }

  void _rebuild() => _suggestions = buildContactIndex(
    _client,
    _book,
    ContactMerges.of(_client),
  ).suggestions;

  Future<void> _save(ContactMerges Function(ContactMerges) change) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = L10n.of(context);
    setState(() => _saving = true);
    try {
      final merges = change(ContactMerges.of(_client));
      await merges.save(_client);
      await ContactNames.of(_client).spreadOver(merges.groups).save(_client);
    } catch (e, s) {
      Logs().w('Zusammenführung nicht gespeichert', e, s);
      messenger.showSnackBar(SnackBar(content: Text(l10n.contactsSaveFailed)));
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _rebuild();
    });
  }

  static Set<String> _keysOf(List<ContactPerson> people) => {
    for (final person in people) ...person.keys,
  };

  /// Ein Schlüssel je Person reicht für die Ablehnung: der Adressbuch-Name
  /// oder die erste Matrix-ID.
  static List<(String, String)> _pairsOf(List<ContactPerson> people) => [
    for (var i = 0; i < people.length; i++)
      for (var j = i + 1; j < people.length; j++)
        (people[i].keys.first, people[j].keys.first),
  ];

  Future<void> _mergeAll() async {
    final count = _suggestions.length;
    final l10n = L10n.of(context);
    final ok = await showOkCancelAlertDialog(
      context: context,
      title: l10n.contactsMergeAllTitle,
      message: l10n.contactsMergeAllMessage(count),
      okLabel: l10n.contactsMergeAll,
      cancelLabel: l10n.cancel,
    );
    if (ok != OkCancelResult.ok) return;
    final groups = List.of(_suggestions);
    await _save((merges) {
      for (final group in groups) {
        merges = merges.withGroup(_keysOf(group));
      }
      return merges;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.contactsMergeSuggestions),
        actions: [
          if (_suggestions.length > 1)
            TextButton(
              onPressed: _saving ? null : _mergeAll,
              child: Text(l10n.contactsMergeAll),
            ),
        ],
      ),
      body: Column(
        children: [
          // Ladebalken klappt weich, Laden, „keine Vorschläge“ und Liste
          // blenden übereinander.
          MotionReveal(
            child: _loading || _saving
                ? const LinearProgressIndicator(minHeight: 2)
                : null,
          ),
          Expanded(
            child: MotionSwitcher(
              scale: 0.98,
              duration: Motion.medium,
              child: _suggestions.isEmpty
                  ? Center(
                      key: ValueKey(_loading),
                      child: Text(
                        _loading
                            ? l10n.contactsSuggestionsLoading
                            : l10n.contactsNoSuggestions,
                      ),
                    )
                  : ListView.builder(
                      key: const ValueKey('list'),
                      padding: const EdgeInsets.all(8),
                      itemCount: _suggestions.length,
                      itemBuilder: (context, i) {
                        final group = _suggestions[i];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final person in group)
                                  PersonSummary(person),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.tonalIcon(
                                      icon: const Icon(
                                        Icons.call_merge_outlined,
                                      ),
                                      label: Text(l10n.contactsMerge),
                                      onPressed: _saving
                                          ? null
                                          : () => _save(
                                              (m) =>
                                                  m.withGroup(_keysOf(group)),
                                            ),
                                    ),
                                    TextButton(
                                      onPressed: _saving
                                          ? null
                                          : () => _save(
                                              (m) => m.withRejected(
                                                _pairsOf(group),
                                              ),
                                            ),
                                      child: Text(
                                        l10n.contactsNotSamePerson,
                                        style: TextStyle(
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
