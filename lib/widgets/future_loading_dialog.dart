// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:async/async.dart';
import 'package:fluffychat/config/popup_style.dart';
import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/utils/localized_exception_extension.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/adaptive_dialog_action.dart';
import 'package:fluffychat/widgets/adaptive_dialogs/app_dialog.dart';
import 'package:fluffychat/widgets/escape_to_close.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix_api_lite/utils/logs.dart';

/// Displays a loading dialog which reacts to the given [future]. The dialog
/// will be dismissed and the value will be returned when the future completes.
/// If an error occured, then [onError] will be called and this method returns
/// null.
Future<Result<T>> showFutureLoadingDialog<T>({
  required BuildContext context,
  Future<T> Function()? future,
  Future<T> Function(void Function(double?) setProgress)? futureWithProgress,
  String? title,
  String? backLabel,
  bool barrierDismissible = false,
  bool delay = true,
  ExceptionContext? exceptionContext,
  bool ignoreError = false,
}) async {
  assert(future != null || futureWithProgress != null);
  final onProgressStream = StreamController<double?>();
  final futureExec =
      futureWithProgress?.call(onProgressStream.add) ?? future!();
  final resultFuture = ResultFuture(futureExec);

  if (delay) {
    var i = 3;
    while (i > 0) {
      final result = resultFuture.result;
      if (result != null) {
        if (result.isError) break;
        return result;
      }
      await Future.delayed(const Duration(milliseconds: 100));
      i--;
    }
  }

  if (!context.mounted) {
    Logs().e(
      'Unable to show loading dialog!',
      Exception('The BuildContext is not mounted!'),
      StackTrace.current,
    );
    return Result.capture(futureExec);
  }

  final result = await showAppDialog<Result<T>>(
    context: context,
    barrierDismissible: barrierDismissible,
    // Messenger (Esc): Esc schließt den Ladedialog nur, wenn ein Tipp
    // daneben es auch dürfte.
    routeSettings: barrierDismissible
        ? null
        : const RouteSettings(name: noEscapeRouteName),
    builder: (BuildContext context) => LoadingDialog<T>(
      future: futureExec,
      title: title,
      backLabel: backLabel,
      exceptionContext: exceptionContext,
      onProgressStream: onProgressStream.stream,
    ),
  );
  return result ??
      Result.error(Exception('FutureDialog canceled'), StackTrace.current);
}

class LoadingDialog<T> extends StatefulWidget {
  final String? title;
  final String? backLabel;
  final Future<T> future;
  final ExceptionContext? exceptionContext;
  final Stream<double?> onProgressStream;

  const LoadingDialog({
    super.key,
    required this.future,
    this.title,
    this.backLabel,
    this.exceptionContext,
    required this.onProgressStream,
  });

  @override
  LoadingDialogState<T> createState() => LoadingDialogState<T>();
}

class LoadingDialogState<T> extends State<LoadingDialog> {
  Object? exception;
  StackTrace? stackTrace;

  @override
  void initState() {
    super.initState();
    widget.future.then(
      (result) {
        if (!mounted) return;
        if (!Navigator.of(context).canPop()) return;
        Navigator.of(context).pop<Result<T>>(Result.value(result));
      },
      onError: (e, s) => setState(() {
        exception = e;
        stackTrace = s;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final exception = this.exception;
    final titleLabel = exception != null
        ? exception.toLocalizedString(context, widget.exceptionContext)
        : widget.title ?? L10n.of(context).loadingPleaseWait;

    // Messenger (Dialog-Stil): kleine Karte mit Kreisel und Text; bei einem
    // Fehler Symbol, Meldung und „Schließen“.
    final style = PopupStyle.of(context);
    // Messenger: Laden → Fehler blendet über, statt zu springen.
    return MotionCrossFade(
      child: exception == null
          ? _buildLoading(context, style, titleLabel)
          : _buildError(context, style, titleLabel, exception),
    );
  }

  Widget _buildLoading(
    BuildContext context,
    PopupStyle style,
    String titleLabel,
  ) => AppDialog(
    key: const ValueKey('loading'),
    maxWidth: style.loadingMaxWidth,
    content: Row(
      spacing: 16,
      children: [
        SizedBox.square(
          dimension: 28,
          child: StreamBuilder(
            stream: widget.onProgressStream,
            builder: (context, snapshot) {
              final progress = snapshot.data;
              if (progress == null) {
                return const CircularProgressIndicator(strokeWidth: 3);
              }
              // Messenger: Fortschritt gleitet statt zu springen.
              return TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: Motion.of(context, Motion.medium),
                curve: Motion.curve,
                builder: (context, value, _) =>
                    CircularProgressIndicator(value: value, strokeWidth: 3),
              );
            },
          ),
        ),
        Expanded(
          child: Text(
            titleLabel,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: style.titleColor),
          ),
        ),
      ],
    ),
  );

  Widget _buildError(
    BuildContext context,
    PopupStyle style,
    String titleLabel,
    Object exception,
  ) => AppDialog(
    key: const ValueKey('error'),
    maxWidth: style.loadingMaxWidth,
    icon: Icon(Icons.error_outline_outlined, color: style.destructiveColor),
    content: Text(
      titleLabel,
      maxLines: 4,
      textAlign: TextAlign.center,
      overflow: TextOverflow.ellipsis,
    ),
    actions: [
      AdaptiveDialogAction(
        autofocus: true,
        onPressed: () => Navigator.of(
          context,
        ).pop<Result<T>>(Result.error(exception, stackTrace)),
        child: Text(widget.backLabel ?? L10n.of(context).close),
      ),
    ],
  );
}

extension DeprecatedApiAccessExtension<T> on Result<T> {
  T? get result => asValue?.value;

  Object? get error => asError?.error;
}
