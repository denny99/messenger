// Messenger (Effekte): Abschnitt „Effekte“ unter Einstellungen → Chat. Zeigt
// alle Effekte aus send_effects.dart mit ihren Auslösern, spielt sie zum
// Ausprobieren über der Seite ab und schaltet sie einzeln oder alle aus.

import 'package:fluffychat/config/setting_keys.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/person_chat/send_effects.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';

class ChatEffectsSettings extends StatelessWidget {
  /// Spielt die Vorschau; die Fläche dazu liegt über der ganzen Seite.
  final SendEffectController effects;

  /// Eine Einstellung hat sich geändert.
  final VoidCallback onChanged;

  const ChatEffectsSettings({
    required this.effects,
    required this.onChanged,
    super.key,
  });

  Future<void> _setAll(bool on) async {
    await AppSettings.chatEffects.setItem(on);
    onChanged();
  }

  Future<void> _setOne(SendEffect effect, bool on) async {
    final off = {...AppSettings.chatEffectsOff.value};
    on ? off.remove(effect.name) : off.add(effect.name);
    await AppSettings.chatEffectsOff.setItem(off.toList());
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final allOn = AppSettings.chatEffects.value;
    final off = AppSettings.chatEffectsOff.value;
    final canPreview = !Motion.reduced(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(
            l10n.chatEffectsSection,
            style: TextStyle(
              color: theme.colorScheme.secondary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SwitchListTile.adaptive(
          title: Text(l10n.chatEffects),
          subtitle: Text(l10n.chatEffectsHint),
          value: allOn,
          onChanged: _setAll,
        ),
        // Die einzelnen Effekte klappen mit dem Hauptschalter auf und zu.
        MotionReveal(
          child: !allOn
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final effect in SendEffect.values)
                      _EffectTile(
                        effect: effect,
                        on: !off.contains(effect.name),
                        onPreview: canPreview
                            ? () => effects.play(effect)
                            : null,
                        onChanged: (on) => _setOne(effect, on),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EffectTile extends StatelessWidget {
  final SendEffect effect;
  final bool on;
  final VoidCallback? onPreview;
  final ValueChanged<bool> onChanged;

  const _EffectTile({
    required this.effect,
    required this.on,
    required this.onPreview,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final phrases = sendEffectPhrases(
      l10n,
      effect,
    ).split('|').map((p) => p.trim()).where((p) => p.isNotEmpty).take(3);
    final triggers = [...phrases, ...effect.emoji].join(', ');
    final onPreview = this.onPreview;

    return ListTile(
      leading: SizedBox(
        width: 32,
        child: Center(
          child: effect.emoji.isEmpty
              ? Icon(Icons.flash_on_outlined, color: theme.colorScheme.primary)
              : Text(effect.emoji.first, style: const TextStyle(fontSize: 22)),
        ),
      ),
      title: Text(sendEffectName(l10n, effect)),
      subtitle: Text(
        l10n.chatEffectTriggers(triggers),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: onPreview,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onPreview != null)
            IconButton(
              tooltip: l10n.messageMenuPlayEffect,
              icon: const Icon(Icons.play_circle_outline),
              onPressed: onPreview,
            ),
          Switch.adaptive(value: on, onChanged: onChanged),
        ],
      ),
    );
  }
}
