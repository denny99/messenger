import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/platform_infos.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:fluffychat/widgets/motion.dart';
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

  String _statusText(L10n l10n) => switch (_controller.status) {
    McpServerStatus.running => l10n.mcpStatusRunning(
      '127.0.0.1:${McpController.port}',
    ),
    McpServerStatus.off => l10n.mcpStatusOff,
    McpServerStatus.waitingForLogin => l10n.mcpStatusWaitingForLogin,
    McpServerStatus.error => l10n.mcpStatusError(switch (_controller.error) {
      McpPortInUse(:final port) => l10n.mcpPortInUse('$port'),
      null => l10n.mcpErrorUnknown,
      final error => '$error',
    }),
  };

  Future<void> _copyCommand() async {
    final command = await _controller.command();
    await Clipboard.setData(ClipboardData(text: command));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(L10n.of(context).mcpCommandCopied)));
  }

  Future<void> _regenerate() async {
    final l10n = L10n.of(context);
    final result = await showOkCancelAlertDialog(
      context: context,
      title: l10n.mcpRegenerateTitle,
      message: l10n.mcpRegenerateMessage,
      okLabel: l10n.mcpRegenerateConfirm,
      cancelLabel: l10n.cancel,
      isDestructive: true,
    );
    if (result != OkCancelResult.ok) return;
    await _controller.regenerateToken();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.mcpTokenRegenerated)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: () => context.go('/rooms/settings')),
        ),
        title: const Text('Claude (MCP)'),
      ),
      body: !PlatformInfos.isDesktop
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l10n.mcpDesktopOnly),
              ),
            )
          : ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => ListView(
                children: [
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.smart_toy_outlined),
                    title: Text(l10n.mcpAccessTitle),
                    // Messenger: Ein neuer Zustand blendet über den alten.
                    subtitle: MotionFade(
                      child: Text(
                        _statusText(l10n),
                        key: ValueKey(_statusText(l10n)),
                        style: _controller.status == McpServerStatus.error
                            ? TextStyle(color: theme.colorScheme.error)
                            : null,
                      ),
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
                      l10n.mcpExplanation,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_outlined),
                    title: Text(l10n.mcpCopyCommand),
                    subtitle: Text(l10n.mcpCopyCommandHint),
                    onTap: _copyCommand,
                  ),
                  ListTile(
                    leading: const Icon(Icons.key_outlined),
                    title: Text(l10n.mcpRegenerateToken),
                    subtitle: Text(l10n.mcpRegenerateTokenHint),
                    onTap: _regenerate,
                  ),
                ],
              ),
            ),
    );
  }
}
