import 'dart:async';

import 'package:fluffychat/config/app_colors.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:url_launcher/url_launcher.dart';

import 'login_texts.dart';
import 'network_accounts.dart';
import 'networks_page.dart';
import 'oauth_redirect_page.dart';
import 'provisioning.dart';

/// Anmeldung bei einer bridgev2-Bridge über die Provisioning-API, ganz ohne
/// Bot-Chat: QR-Code als Bild, Codes zum Abtippen, Eingabefelder für
/// Adressen, Passwörter und Bestätigungscodes, Fortschritt und Fehler.
///
/// Gibt `true` zurück, wenn ein Konto verbunden wurde.
class NetworkLoginPage extends StatefulWidget {
  final Client client;
  final NetworkSpec spec;
  final BridgeLoginFlow flow;

  const NetworkLoginPage({
    super.key,
    required this.client,
    required this.spec,
    required this.flow,
  });

  @override
  State<NetworkLoginPage> createState() => _NetworkLoginPageState();
}

class _NetworkLoginPageState extends State<NetworkLoginPage> {
  late final BridgeProvisioning _api = provisioningFor(
    widget.client,
    widget.spec,
  );
  BridgeLoginStep? _step;
  String? _error;
  bool _busy = false;
  final _controllers = <String, TextEditingController>{};
  final _selected = <String, String>{};
  final _formKey = GlobalKey<FormState>();
  final _pastedUrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    final step = _step;
    if (step != null && step.type != LoginStepType.complete) {
      unawaited(_api.cancelLogin(step.loginId).whenComplete(_api.close));
    } else {
      _api.close();
    }
    for (final c in _controllers.values) {
      c.dispose();
    }
    _pastedUrl.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
      _step = null;
    });
    try {
      _show(await _api.startLogin(widget.flow.id));
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    Logs().w('Anmeldung bei ${widget.spec.label}', e);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = loginErrorText(L10n.of(context), e);
    });
  }

  void _show(BridgeLoginStep step) {
    if (!mounted) return;
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    _selected.clear();
    for (final f in step.fields) {
      if (f.type == 'select') {
        final initial = f.defaultValue ?? f.options.firstOrNull;
        if (initial != null) _selected[f.id] = initial;
      } else {
        _controllers[f.id] = TextEditingController(text: f.defaultValue);
      }
    }
    setState(() {
      _step = step;
      _busy = false;
      _error = null;
    });
    if (step.type == LoginStepType.displayAndWait) unawaited(_wait(step));
  }

  /// Wartet, bis die Bridge weiterkommt; ein neuer QR-Code ist ein neuer
  /// Schritt. Schließt der Proxy die Anfrage vorher (504), bricht das auch
  /// das Warten der Bridge ab, und die App fragt erneut. Selbst bricht die
  /// App nicht ab: Sonst käme die Bridge weiter, ohne dass die App es merkt.
  Future<void> _wait(BridgeLoginStep step) async {
    while (mounted && identical(_step, step)) {
      try {
        final next = await _api.waitStep(step);
        if (mounted && identical(_step, step)) _show(next);
        return;
      } on ProvisioningException catch (e) {
        if (e.statusCode == 504) continue;
        if (mounted && identical(_step, step)) _fail(e);
        return;
      } catch (e) {
        if (mounted && identical(_step, step)) _fail(e);
        return;
      }
    }
  }

  Future<void> _submit() async {
    final step = _step;
    if (step == null || !(_formKey.currentState?.validate() ?? true)) return;
    final values = <String, String>{
      for (final f in step.fields)
        f.id: loginInputValue(
          widget.spec.slug,
          step.stepId,
          f.id,
          f.type == 'select'
              ? (_selected[f.id] ?? '')
              : _controllers[f.id]!.text,
        ),
    };
    setState(() => _busy = true);
    try {
      _show(await _api.submitStep(step, values));
    } catch (e) {
      // Ein abgelehntes Passwort soll man korrigieren können: der Schritt
      // bleibt stehen, nur mit Fehler darüber.
      Logs().w('Eingabe bei ${widget.spec.label} abgelehnt', e);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = loginErrorText(L10n.of(context), e);
        });
      }
    }
  }

  /// Gmail: Google leitet nach dem Zulassen auf 127.0.0.1 um, das der Pi
  /// nicht ist. Die App fängt die Adresse ab und gibt sie der Bridge mit
  /// `!matrimail oauth paste-code` (stumm im Bot-Chat); die wartende Anfrage
  /// geht danach von selbst weiter.
  Future<void> _openOAuth(String url) async {
    final redirect = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => OAuthRedirectPage(url: url),
      ),
    );
    if (redirect != null) await _pasteRedirect(redirect);
  }

  Future<void> _pasteRedirect(String redirect) async {
    final url = redirect.trim();
    if (!url.startsWith('http://127.0.0.1') &&
        !url.startsWith('http://localhost')) {
      setState(() => _error = L10n.of(context).networkLoginNotRedirectAddress);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reply = await bridgeCommandReply(
        widget.client,
        widget.spec.botLocalpart,
        '!matrimail oauth paste-code $url',
      );
      Logs().i('paste-code: ${reply.split('\n').first}');
      // Weiter geht es, sobald die wartende Anfrage zurückkommt.
      if (mounted) setState(() => _busy = false);
    } catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = L10n.of(context);
    final step = _step;
    return Scaffold(
      appBar: AppBar(
        leading: const CloseButton(),
        title: Text(l10n.networkLoginTitle(widget.spec.displayName(l10n))),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  loginFlowLabel(
                    L10n.of(context),
                    widget.flow,
                    slug: widget.spec.slug,
                  ),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                // Messenger: Fehler klappt auf und zu, statt zu springen.
                MotionReveal(
                  child: _error == null
                      ? null
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _ErrorBox(message: _error!),
                            const SizedBox(height: 12),
                            if (step == null ||
                                step.type != LoginStepType.userInput)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: FilledButton.tonalIcon(
                                  onPressed: _busy ? null : _start,
                                  icon: const Icon(Icons.refresh_outlined),
                                  label: Text(l10n.networkLoginRestart),
                                ),
                              ),
                          ],
                        ),
                ),
                // Ein neuer Schritt blendet ein, die Höhe gleitet mit. Der
                // alte Schritt geht sofort: Formular und Eingabefelder
                // dürfen nicht zweimal im Baum stehen.
                MotionFade(
                  crossFade: false,
                  child: Column(
                    key: ValueKey(
                      step == null
                          ? 'start-${_error == null}'
                          : '${step.loginId}/${step.stepId}/${step.type}',
                    ),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (step == null && _error == null)
                        _Progress(l10n.networkLoginStarting),
                      if (step != null) ..._stepContent(theme, step),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _stepContent(ThemeData theme, BridgeLoginStep step) {
    final l10n = L10n.of(context);
    final text = loginStepText(
      l10n,
      widget.spec.slug,
      step,
      qrHint: widget.spec.qrHint(l10n),
    );
    switch (step.type) {
      case LoginStepType.userInput:
        return [
          _StepIntro(text),
          Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                children: [
                  for (final f in step.fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _field(step, f),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _busy ? null : _submit,
            child: MotionSwitcher(
              child: _busy
                  ? const SizedBox.square(
                      key: ValueKey('busy'),
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(text.button, key: const ValueKey('label')),
            ),
          ),
        ];
      case LoginStepType.displayAndWait:
        return _displayContent(theme, step, text);
      case LoginStepType.complete:
        return [
          const SizedBox(height: 24),
          Icon(
            Icons.check_circle_outline,
            size: 64,
            color: theme.appColors.success,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.networkLoginConnected(widget.spec.displayName(l10n)),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.networkLoginChatsAppear,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          Center(
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.networkLoginDone),
            ),
          ),
        ];
      case LoginStepType.cookies:
      case LoginStepType.unknown:
        return [
          _ErrorBox(message: l10n.networkLoginStepUnsupported(step.type.wire)),
        ];
    }
  }

  List<Widget> _displayContent(
    ThemeData theme,
    BridgeLoginStep step,
    LoginStepText text,
  ) {
    final data = step.displayData ?? '';
    final l10n = L10n.of(context);
    return [
      if (step.displaysUrl && text.lead.isNotEmpty) ...[
        _MarkdownText(text.lead, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
      ],
      if (step.displayType == LoginDisplayType.qr && data.isNotEmpty)
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              // Weiß mit Rand, sonst scannen manche Kameras im Dunkelmodus
              // schlecht.
              color: Colors.white, // theme-ok: QR
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox.square(
              dimension: 260,
              child: PrettyQrView.data(
                data: data,
                decoration: const PrettyQrDecoration(
                  shape: PrettyQrSquaresSymbol(
                    color: Colors.black, // theme-ok: QR
                  ),
                ),
              ),
            ),
          ),
        )
      else if (step.displaysUrl) ...[
        FilledButton.icon(
          onPressed: _busy ? null : () => _openOAuth(data),
          icon: const Icon(Icons.login_outlined),
          label: Text(l10n.networkLoginWithGoogle),
        ),
        const SizedBox(height: 12),
        Text(l10n.networkLoginOAuthFallback, style: theme.textTheme.bodySmall),
        TextButton.icon(
          onPressed: () =>
              launchUrl(Uri.parse(data), mode: LaunchMode.externalApplication),
          icon: const Icon(Icons.open_in_browser_outlined),
          label: Text(l10n.networkLoginOpenInBrowser),
        ),
        TextField(
          controller: _pastedUrl,
          decoration: InputDecoration(
            labelText: l10n.networkLoginRedirectAddress,
            suffixIcon: IconButton(
              icon: const Icon(Icons.send_outlined),
              onPressed: _busy ? null : () => _pasteRedirect(_pastedUrl.text),
            ),
          ),
          keyboardType: TextInputType.url,
          onSubmitted: _pasteRedirect,
        ),
      ] else if (data.isNotEmpty &&
          (step.displayType == LoginDisplayType.code ||
              step.displayType == LoginDisplayType.emoji))
        Center(
          child: Column(
            children: [
              SelectableText(
                data,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontFamily: 'monospace',
                  letterSpacing: 4,
                ),
              ),
              TextButton.icon(
                onPressed: () => Clipboard.setData(ClipboardData(text: data)),
                icon: const Icon(Icons.copy_outlined),
                label: Text(l10n.copy),
              ),
            ],
          ),
        ),
      const SizedBox(height: 20),
      if (!step.displaysUrl) _StepIntro(text),
      MotionReveal(
        child: _error == null
            ? _Progress(
                step.displayType == LoginDisplayType.qr
                    ? l10n.networkLoginWaitingForScan
                    : l10n.networkLoginWaiting,
              )
            : null,
      ),
    ];
  }

  Widget _field(BridgeLoginStep step, BridgeLoginField f) {
    final text = loginFieldText(L10n.of(context), widget.spec.slug, step, f);
    if (f.type == 'select' && f.options.isNotEmpty) {
      return DropdownButtonFormField<String>(
        initialValue: _selected[f.id],
        decoration: InputDecoration(
          labelText: text.label,
          helperText: text.helper,
          helperMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final o in f.options) DropdownMenuItem(value: o, child: Text(o)),
        ],
        onChanged: (v) => setState(() => _selected[f.id] = v ?? ''),
      );
    }
    return TextFormField(
      controller: _controllers[f.id],
      obscureText: f.secret,
      enableSuggestions: !f.secret,
      autocorrect: false,
      keyboardType: switch (f.type) {
        'phone_number' => TextInputType.phone,
        'email' => TextInputType.emailAddress,
        '2fa_code' => TextInputType.number,
        'url' || 'domain' => TextInputType.url,
        _ => TextInputType.text,
      },
      autofillHints: switch (f.type) {
        'password' => const [AutofillHints.password],
        'email' => const [AutofillHints.email],
        'phone_number' => const [AutofillHints.telephoneNumber],
        '2fa_code' => const [AutofillHints.oneTimeCode],
        'username' => const [AutofillHints.username],
        _ => null,
      },
      decoration: InputDecoration(
        labelText: text.label,
        helperText: text.helper,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
      validator: (v) => f.validate(L10n.of(context), v?.trim() ?? ''),
      onFieldSubmitted: (_) => _submit(),
    );
  }
}

/// Hauptsatz, sichtbare Liste und eingeklappte Hilfe eines Schritts.
class _StepIntro extends StatelessWidget {
  final LoginStepText text;
  const _StepIntro(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (text.problem != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              text.problem!,
              style: TextStyle(color: scheme.onTertiaryContainer),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (text.lead.isNotEmpty) ...[
          _MarkdownText(text.lead, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
        ],
        if (text.items.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in text.items)
                  Padding(
                    padding: EdgeInsets.only(
                      top: line.header ? 8 : 2,
                      bottom: line.header ? 4 : 2,
                    ),
                    child: Text(
                      line.text,
                      style: line.header
                          ? theme.textTheme.labelLarge
                          : theme.textTheme.bodyMedium,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (text.help.isNotEmpty) ...[
          Card.outlined(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: const Icon(Icons.help_outline),
              title: Text(text.helpTitle),
              shape: const Border(),
              collapsedShape: const Border(),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final h in text.help)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  '),
                        Expanded(
                          child: _MarkdownText(
                            h,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

/// Eine Zeile mit `**fett**` und `` `Code` `` aus den Texten der Bridges.
class _MarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const _MarkdownText(this.text, {this.style});

  @override
  Widget build(BuildContext context) => SelectableText.rich(
    TextSpan(
      style: style,
      children: [
        for (final p in inlineMarkdown(text))
          TextSpan(
            text: p.text,
            style: p.bold
                ? const TextStyle(fontWeight: FontWeight.bold)
                : p.code
                ? const TextStyle(fontFamily: 'monospace')
                : null,
          ),
      ],
    ),
  );
}

class _Progress extends StatelessWidget {
  final String text;
  const _Progress(this.text);

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 12),
      Text(text),
    ],
  );
}

class _ErrorBox extends StatelessWidget {
  final String message;
  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
