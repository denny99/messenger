import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/avatar.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';

import 'contact_index.dart';

/// Bild aus dem Adressbuch, sonst das Profilbild aus einem Chat, sonst
/// Initialen.
class PersonAvatar extends StatelessWidget {
  final ContactPerson person;
  final double size;

  const PersonAvatar(this.person, {this.size = Avatar.defaultSize, super.key});

  @override
  Widget build(BuildContext context) {
    final thumbnail = person.thumbnail;
    final image = thumbnail != null
        ? ClipOval(
                child: Image.memory(
                  thumbnail,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              )
              as Widget
        : Avatar(mxContent: person.avatarUrl, name: person.name, size: size);
    // Messenger (Geburtstag): am Geburtstag ein Partyhut schräg oben rechts.
    // Immer derselbe Aufbau, damit der Hut aufploppt, wenn der Geburtstag
    // erst mit dem Adressbuch kommt.
    return PartyHat(
      size: size,
      visible: person.hasBirthdayToday(),
      child: image,
    );
  }
}

/// Messenger (Geburtstag): setzt einem runden Bild der Kantenlänge [size]
/// einen kleinen Partyhut auf. Der Hut ragt über das Bild hinaus, ohne
/// den Platz im Layout zu ändern.
class PartyHat extends StatelessWidget {
  final double size;
  final Widget child;

  /// Ohne Hut nur [child]; ein Wechsel ploppt den Hut auf oder weg.
  final bool visible;

  const PartyHat({
    required this.size,
    required this.child,
    this.visible = true,
    super.key,
  });

  static const asset = 'assets/logo/empty/logo_party_hat.png';

  @override
  Widget build(BuildContext context) {
    final width = size * 0.5;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          top: -size * 0.4,
          right: -size * 0.14,
          child: IgnorePointer(
            child: MotionPop(
              visible: visible,
              alignment: Alignment.bottomLeft,
              child: Transform.rotate(
                angle: 0.42,
                child: Image.asset(
                  asset,
                  width: width,
                  height: width * 75 / 60,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Messenger (Geburtstag): kleiner Hinweis „Hat heute Geburtstag“ neben dem
/// Namen in Chatliste und Chat-Kopf.
class BirthdayHint extends StatelessWidget {
  final double fontSize;

  const BirthdayHint({this.fontSize = 11, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onTertiaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cake_outlined, size: fontSize + 2, color: color),
            const SizedBox(width: 3),
            Text(
              L10n.of(context).birthdayToday,
              maxLines: 1,
              style: TextStyle(fontSize: fontSize, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rundes Logo eines Netzes, für Matrix ein Symbol.
class NetworkLogo extends StatelessWidget {
  final ChatNetwork network;
  final double size;

  const NetworkLogo(this.network, {this.size = 18, super.key});

  @override
  Widget build(BuildContext context) {
    final asset = network.logoAsset;
    if (asset != null) {
      return ClipOval(
        child: Image.asset(asset, width: size, height: size),
      );
    }
    final theme = Theme.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.forum_outlined,
        size: size * 0.6,
        color: theme.colorScheme.onPrimaryContainer,
      ),
    );
  }
}

/// Logos mehrerer Netze als Stapel, die sich überlappen: höchstens [max]
/// Logos, der Rest als „+n“. [faded] sind Netze ohne Chat (blass). Der Ring
/// in [ringColor] trennt die Logos voneinander.
class NetworkLogoStack extends StatelessWidget {
  final List<ChatNetwork> networks;
  final List<ChatNetwork> faded;
  final double size;
  final int max;
  final Color ringColor;

  const NetworkLogoStack({
    required this.networks,
    this.faded = const [],
    this.size = 16,
    this.max = 3,
    required this.ringColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    // Jedes Netz nur einmal (es trägt den Key seines Logos).
    final seen = <ChatNetwork>{};
    final all = [
      for (final n in networks)
        if (seen.add(n)) (n, false),
      for (final n in faded)
        if (seen.add(n)) (n, true),
    ];
    if (all.isEmpty) return const SizedBox.shrink();
    final shown = all.take(max).toList();
    final rest = all.length - shown.length;
    const ring = 1.5;
    final outer = size + 2 * ring;
    final step = size * 0.65;
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: outer + step * (shown.length - 1),
          height: outer,
          child: Stack(
            children: [
              // Messenger: ein Netz, das einen Chat bekommt, wird weich vom
              // blassen zum vollen Logo (Key je Netz, nicht je Platz).
              for (var i = shown.length - 1; i >= 0; i--)
                Positioned(
                  key: ValueKey(shown[i].$1),
                  left: step * i,
                  child: Container(
                    padding: const EdgeInsets.all(ring),
                    decoration: BoxDecoration(
                      color: ringColor,
                      shape: BoxShape.circle,
                    ),
                    child: AnimatedOpacity(
                      opacity: shown[i].$2 ? 0.45 : 1,
                      duration: Motion.of(context, Motion.fast),
                      curve: Motion.curve,
                      child: NetworkLogo(shown[i].$1, size: size),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (rest > 0)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text(
              '+$rest',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Eine Person mit Bild, Name und den Logos ihrer Netze; für Vorschläge und
/// Auswahllisten.
class PersonSummary extends StatelessWidget {
  final ContactPerson person;

  const PersonSummary(this.person, {super.key});

  @override
  Widget build(BuildContext context) {
    final entry = person.entry;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PersonAvatar(person),
      title: Text(person.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Row(
        children: [
          for (final network in person.networks)
            Padding(
              padding: const EdgeInsets.only(right: 4, top: 2),
              child: NetworkLogo(network, size: 18),
            ),
          if (entry != null)
            Flexible(
              child: Text(
                entry.containerName.isEmpty
                    ? L10n.of(context).contactsAddressBook
                    : L10n.of(
                        context,
                      ).contactsAddressBookContainer(entry.containerName),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}

/// Kleiner Kreis mit dem Logo eines Netzes, unten links an einem Avatar
/// (Netz der letzten Nachricht). Der Rand in [borderColor] trennt ihn vom
/// Bild.
class NetworkBadge extends StatelessWidget {
  final ChatNetwork network;
  final Color? borderColor;
  final double size;

  const NetworkBadge(
    this.network, {
    this.borderColor,
    this.size = 18,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(1.5),
    decoration: BoxDecoration(
      color: borderColor ?? Theme.of(context).colorScheme.surface,
      shape: BoxShape.circle,
    ),
    child: NetworkLogo(network, size: size),
  );
}

/// [child] (ein Avatar) mit [NetworkBadge] unten links; ohne Netz nur
/// [child].
class WithNetworkBadge extends StatelessWidget {
  final Widget child;
  final ChatNetwork? network;
  final Color? borderColor;

  const WithNetworkBadge({
    required this.child,
    required this.network,
    this.borderColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final network = this.network;
    if (network == null || network == ChatNetwork.matrix) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: -3,
          bottom: -3,
          child: NetworkBadge(network, borderColor: borderColor),
        ),
      ],
    );
  }
}
