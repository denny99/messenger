import 'package:fluffychat/seasons/season_calendar.dart';
import 'package:fluffychat/seasons/season_scene_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'timeline_widgets.dart';

/// Typ der Account-Daten mit den Hintergründen einzelner Chats.
///
/// Wie die Zusammenführungen (contact_merges.dart) in den Matrix-Account-Daten,
/// damit Mac und iPhone denselben Hintergrund zeigen; ein eigenes Bild liegt
/// wie das Hintergrundbild aller Chats als mxc-Datei auf dem Server.
///
/// Form: `{"chats": {"<id>": {"kind": "season", "season": "winter"}, …}}`.
/// Schlüssel sind die IDs der Einzelchats einer Person ([ContactChat.userId]:
/// Matrix-ID des Gegenübers, bei einem Raum ohne Person die Raum-ID). Der
/// Schlüssel der Route taugt nicht, er ändert sich, sobald ein Chat mit
/// kleinerer ID dazukommt; deshalb steht der Hintergrund unter jeder ID der
/// Person und überlebt so Zusammenführen und Trennen.
const chatBackgroundsAccountDataType = 'com.deltastone.chat_backgrounds';

enum ChatBackgroundKind {
  /// Gar kein Hintergrund, auch wenn für alle Chats einer gesetzt ist.
  none,

  /// Die Saison-Szene, auch wenn der Saison-Look aus ist.
  season,

  /// Ein Farbverlauf aus dem Farbschema ([ChatBackground.gradientOf]).
  gradient,

  /// Ein eigenes Bild.
  image,
}

/// Messenger (Hintergrund je Chat): was hinter dem Verlauf eines Chats liegt,
/// wenn es vom Hintergrund aller Chats abweicht. Kein Eintrag heißt
/// „Standard“, also der Hintergrund aus den Einstellungen.
@immutable
class ChatBackground {
  final ChatBackgroundKind kind;

  /// Szene: eine feste Saison, null für die gerade geltende.
  final Season? season;

  /// Verlauf: Nummer unter [gradientCount].
  final int gradient;

  /// Bild: mxc-Adresse.
  final Uri? image;

  const ChatBackground.none()
    : kind = ChatBackgroundKind.none,
      season = null,
      gradient = 0,
      image = null;

  const ChatBackground.season([this.season])
    : kind = ChatBackgroundKind.season,
      gradient = 0,
      image = null;

  const ChatBackground.gradient(this.gradient)
    : kind = ChatBackgroundKind.gradient,
      season = null,
      image = null;

  const ChatBackground.image(Uri this.image)
    : kind = ChatBackgroundKind.image,
      season = null,
      gradient = 0;

  /// Zahl der Farbverläufe zur Auswahl.
  static const gradientCount = 4;

  /// Liest einen Eintrag der Account-Daten; null bei allem Unbekannten.
  static ChatBackground? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = ChatBackgroundKind.values.asNameMap()[json['kind']];
    return switch (kind) {
      ChatBackgroundKind.none => const ChatBackground.none(),
      ChatBackgroundKind.season => ChatBackground.season(
        Season.values.asNameMap()[json['season']],
      ),
      ChatBackgroundKind.gradient => switch (json['gradient']) {
        final int i when i >= 0 && i < gradientCount => ChatBackground.gradient(
          i,
        ),
        _ => null,
      },
      ChatBackgroundKind.image => switch (Uri.tryParse(
        json['image'] is String ? json['image'] as String : '',
      )) {
        final Uri url when url.scheme == 'mxc' => ChatBackground.image(url),
        _ => null,
      },
      null => null,
    };
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (kind == ChatBackgroundKind.season && season != null)
      'season': season!.name,
    if (kind == ChatBackgroundKind.gradient) 'gradient': gradient,
    if (kind == ChatBackgroundKind.image) 'image': image.toString(),
  };

  /// Verlauf Nummer [index] aus dem Farbschema: in hell und dunkel die
  /// passenden Container-Töne, also nie grell und immer lesbar.
  static LinearGradient gradientOf(int index, ColorScheme scheme) =>
      switch (index % gradientCount) {
        0 => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.primaryContainer, scheme.surface],
        ),
        1 => LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.secondaryContainer, scheme.tertiaryContainer],
        ),
        2 => LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [scheme.tertiaryContainer, scheme.primaryContainer],
        ),
        _ => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.surfaceContainerHighest, scheme.surfaceContainerLow],
        ),
      };

  @override
  bool operator ==(Object other) =>
      other is ChatBackground &&
      other.kind == kind &&
      other.season == season &&
      other.gradient == gradient &&
      other.image == image;

  @override
  int get hashCode => Object.hash(kind, season, gradient, image);
}

/// Die Hintergründe der Chats in den Account-Daten ([chatBackgroundsAccountDataType]).
abstract final class ChatBackgrounds {
  static final _changes = _Changes();

  /// Meldet jede Änderung, hier gespeichert oder per Sync von einem anderen
  /// Gerät ([notifyChanged]).
  static Listenable get changes => _changes;

  static void notifyChanged() => _changes.notify();

  /// Alle Einträge, je ID eines Einzelchats.
  static Map<String, ChatBackground> all(Client client) {
    final chats =
        client.accountData[chatBackgroundsAccountDataType]?.content['chats'];
    if (chats is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in chats.entries)
        if (key is String) key: ?ChatBackground.fromJson(value),
    };
  }

  /// Der Hintergrund eines Chats mit den Einzelchats [chatIds], null für
  /// „Standard“. Stehen unter den IDs verschiedene (etwa nach dem
  /// Zusammenführen zweier Personen), gilt der der kleinsten ID.
  static ChatBackground? of(Client client, Iterable<String> chatIds) {
    if (chatIds.isEmpty) return null;
    final all = ChatBackgrounds.all(client);
    if (all.isEmpty) return null;
    for (final id in chatIds.toList()..sort()) {
      if (all[id] case final background?) return background;
    }
    return null;
  }

  /// Neuer Inhalt der Account-Daten: [background] unter jeder ID aus
  /// [chatIds], null entfernt die Einträge („Standard“). Alles andere bleibt.
  static Map<String, Object?> contentWith(
    Map<String, Object?>? content,
    Iterable<String> chatIds,
    ChatBackground? background,
  ) {
    final old = content?['chats'];
    final chats = <String, Object?>{
      if (old is Map)
        for (final MapEntry(:key, :value) in old.entries)
          if (key is String) key: value,
    };
    for (final id in chatIds) {
      if (background == null) {
        chats.remove(id);
      } else {
        chats[id] = background.toJson();
      }
    }
    return {...?content, 'chats': chats};
  }

  /// Speichert den Hintergrund für die Einzelchats [chatIds] und meldet die
  /// Änderung sofort (der Sync bringt sie erst später).
  static Future<void> set(
    Client client,
    Iterable<String> chatIds,
    ChatBackground? background,
  ) async {
    final content = contentWith(
      client.accountData[chatBackgroundsAccountDataType]?.content,
      chatIds,
      background,
    );
    await client.setAccountData(
      client.userID!,
      chatBackgroundsAccountDataType,
      content,
    );
    client.accountData[chatBackgroundsAccountDataType] = BasicEvent(
      type: chatBackgroundsAccountDataType,
      content: content,
    );
    notifyChanged();
  }
}

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Zeichnet einen eigenen Hintergrund ([ChatBackground]) hinter den Verlauf;
/// ein eigenes Bild mit Deckkraft und Unschärfe aus den Einstellungen.
class ChatBackgroundView extends StatelessWidget {
  final Client client;
  final ChatBackground background;

  const ChatBackgroundView(this.client, this.background, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (background.kind) {
      ChatBackgroundKind.none => const SizedBox.shrink(),
      ChatBackgroundKind.season => SeasonSceneView(
        season: background.season ?? seasonFor(DateTime.now()),
        dark: theme.brightness == Brightness.dark,
      ),
      ChatBackgroundKind.gradient => DecoratedBox(
        decoration: BoxDecoration(
          gradient: ChatBackground.gradientOf(
            background.gradient,
            theme.colorScheme,
          ),
        ),
        child: const SizedBox.expand(),
      ),
      ChatBackgroundKind.image => TimelineWallpaper(
        client,
        url: background.image,
      ),
    };
  }
}
