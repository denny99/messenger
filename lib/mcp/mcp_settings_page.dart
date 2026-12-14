import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'mcp_controller.dart';

/// Einstellungen › Claude (MCP): schaltet den lokalen Zugang für Claude Code
/// ein und gibt den fertigen Befehl zum Eintragen mit dem echten Token.
class McpSettingsPage extends StatefulWidget {
  const McpSettingsPage({super.key});

  @override
  State<McpSettingsPage> createState() => _McpSettingsPageState();
}

class _McpSettingsPageState extends State<McpSettingsPage> {
  final _controller = McpController.instance;

  @override
  void initState() {
    super.initState();
    // Falls man sich erst nach dem App-Start angemeldet hat.
    _controller.sync();
  }

  String get _statusText => switch (_controller.status) {
    McpServerStatus.running => 'Läuft auf 127.0.0.1:${McpController.port}',
    McpServerStatus.off => 'Aus',
    McpServerStatus.waitingForLogin => 'Wartet auf die Anmeldung',
    McpServerStatus.error =>
      'Fehler: ${_controller.errorMessage ?? 'unbekannt'}',
  };

  Future<void> _copyCommand() async {
    final command = await _controller.command();
    await Clipboard.setData(ClipboardData(text: command));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Befehl kopiert. Im Terminal einfügen und ausführen.'),
      ),
    );
  }

  Future<void> _regenerate() async {
    final result = await showOkCancelAlertDialog(
      context: context,
      title: 'Token neu erzeugen?',
      message:
          'Der alte Token gilt sofort nicht mehr. Danach in Claude Code '
          '„claude mcp remove --scope user messenger“ ausführen und den neuen '
          'Befehl eintragen.',
      okLabel: 'Neu erzeugen',
      cancelLabel: 'Abbrechen',
      isDestructive: true,
    );
    if (result != OkCancelResult.ok) return;
    await _controller.regenerateToken();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Neuer Token erzeugt. Befehl neu kopieren.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: () => context.go('/rooms/settings')),
        ),
        title: const Text('Claude (MCP)'),
      ),
      body: !PlatformInfos.isDesktop
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Nur in der Desktop-App verfügbar.'),
              ),
            )
          : ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => ListView(
                children: [
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.smart_toy_outlined),
                    title: const Text('Zugang für Claude Code'),
                    subtitle: Text(
                      _statusText,
                      style: _controller.status == McpServerStatus.error
                          ? TextStyle(color: theme.colorScheme.error)
                          : null,
                    ),
                    value: _controller.enabled,
                    onChanged: _controller.setEnabled,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Text(
                      'Claude Code auf diesem Mac kann damit Chats auflisten, '
                      'Nachrichten lesen, Kontakte finden und Nachrichten '
                      'senden, über diese App und ihre Verschlüsselung. Der '
                      'Zugang ist nur lokal (127.0.0.1) erreichbar und nur, '
                      'solange die App läuft. Claude fragt vor dem Senden '
                      'nach.\n\n'
                      'Wer den Token kennt, kann Nachrichten lesen und in '
                      'deinem Namen senden, solange die App läuft. Den Befehl '
                      'daher nicht weitergeben; bei Verdacht den Token neu '
                      'erzeugen.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_outlined),
                    title: const Text('Befehl kopieren'),
                    subtitle: const Text(
                      'claude mcp add … mit Token, einmal im Terminal '
                      'ausführen',
                    ),
                    onTap: _copyCommand,
                  ),
                  ListTile(
                    leading: const Icon(Icons.key_outlined),
                    title: const Text('Token neu erzeugen'),
                    subtitle: const Text(
                      'Der alte Token gilt danach sofort nicht mehr',
                    ),
                    onTap: _regenerate,
                  ),
                ],
              ),
            ),
    );
  }
}
