import 'package:fluffychat/widgets/avatar.dart';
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
    if (thumbnail != null) {
      return ClipOval(
        child: Image.memory(
          thumbnail,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    return Avatar(mxContent: person.avatarUrl, name: person.name, size: size);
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
                    ? 'Adressbuch'
                    : 'Adressbuch · ${entry.containerName}',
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
