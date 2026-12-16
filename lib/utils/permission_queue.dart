import 'package:synchronized/synchronized.dart';

/// Messenger (Android): Systemabfragen für Berechtigungen nacheinander.
///
/// Android zeigt je Activity nur eine Abfrage. Kommt eine zweite dazu, lehnt
/// es sie sofort und ohne Meldung ab. Beim ersten Start wollen Adressbuch und
/// Mitteilungen gleichzeitig fragen; die Frage nach den Mitteilungen fiel so
/// weg, und bis zum nächsten Start kam kein Push an.
final permissionQueue = Lock();
