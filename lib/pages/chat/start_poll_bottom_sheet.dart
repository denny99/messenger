// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:fluffychat/l10n/l10n.dart';
import 'package:fluffychat/pages/chat/trust_user_key_dialog.dart';
import 'package:fluffychat/utils/localized_exception_extension.dart';
import 'package:fluffychat/widgets/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

class StartPollBottomSheet extends StatefulWidget {
  final Room room;
  const StartPollBottomSheet({required this.room, super.key});

  @override
  State<StartPollBottomSheet> createState() => _StartPollBottomSheetState();
}

class _StartPollBottomSheetState extends State<StartPollBottomSheet> {
  final TextEditingController _bodyController = TextEditingController();
  bool _allowMultipleAnswers = false;
  final List<TextEditingController> _answers = [
    TextEditingController(),
    TextEditingController(),
  ];

  /// Antworten, die später dazukamen und hereinwachsen.
  final Set<TextEditingController> _addedAnswers = {};
  PollKind _pollKind = PollKind.disclosed;

  bool _canCreate = false;

  bool isLoading = false;

  String? _txid;

  Future<void> _createPoll() async {
    final proceed = await showTrustUserInRoomDialog(context, widget.room);
    if (!proceed || !mounted) return;
    try {
      var id = 0;
      _txid ??= widget.room.client.generateUniqueTransactionId();
      await widget.room.startPoll(
        question: _bodyController.text.trim(),
        answers: _answers
            .map(
              (answerController) => PollAnswer(
                id: (++id).toString(),
                mText: answerController.text.trim(),
              ),
            )
            .toList(),
        kind: _pollKind,
        maxSelections: _allowMultipleAnswers ? _answers.length : 1,
        txid: _txid,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e, s) {
      Logs().w('Unable to create poll', e, s);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
    }
  }

  void _updateCanCreate([_]) {
    final newCanCreate =
        _bodyController.text.trim().isNotEmpty &&
        !_answers.any((controller) => controller.text.trim().isEmpty);
    if (_canCreate != newCanCreate) {
      setState(() {
        _canCreate = newCanCreate;
      });
    }
  }

  @override
  void dispose() {
    _bodyController.dispose();
    for (final answerController in _answers) {
      answerController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const maxAnswers = 10;
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: Navigator.of(context).pop),
        title: Text(L10n.of(context).startPoll),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        children: [
          TextField(
            controller: _bodyController,
            minLines: 2,
            maxLines: 4,
            maxLength: 1024,
            onChanged: _updateCanCreate,
            decoration: InputDecoration(
              hintText: L10n.of(context).pollQuestion,
              counter: const SizedBox.shrink(),
            ),
          ),
          const Divider(height: 32),
          // Messenger (Bewegung): eine neue Antwort wächst herein.
          ..._answers.map(
            (answerController) => _GrowIn(
              key: ObjectKey(answerController),
              animate: _addedAnswers.contains(answerController),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: TextField(
                  controller: answerController,
                  onChanged: _updateCanCreate,
                  maxLength: 64,
                  decoration: InputDecoration(
                    counter: const SizedBox.shrink(),
                    hintText: L10n.of(context).answerOption,
                    suffixIcon: _answers.length == 2
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.cancel_outlined),
                            onPressed: () => setState(() {
                              _addedAnswers.remove(answerController);
                              _answers.remove(answerController..dispose());
                            }),
                          ),
                  ),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add_outlined),
              onPressed: _answers.length < maxAnswers
                  ? () => setState(() {
                      final controller = TextEditingController();
                      _answers.add(controller);
                      _addedAnswers.add(controller);
                    })
                  : null,
              label: Text(L10n.of(context).addAnswerOption),
            ),
          ),
          const Divider(height: 32),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Switch.adaptive(
              value: _pollKind == PollKind.disclosed,
              onChanged: (allow) => setState(() {
                _pollKind = allow ? PollKind.disclosed : PollKind.undisclosed;
              }),
            ),
            title: Text(L10n.of(context).answersVisible),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Switch.adaptive(
              value: _allowMultipleAnswers,
              onChanged: (allow) => setState(() {
                _allowMultipleAnswers = allow;
              }),
            ),
            title: Text(L10n.of(context).allowMultipleAnswers),
          ),
          ElevatedButton(
            onPressed: !isLoading && _canCreate ? _createPoll : null,
            child: MotionSwitcher(
              scale: 1,
              child: isLoading
                  ? const LinearProgressIndicator(key: ValueKey('loading'))
                  : Text(
                      L10n.of(context).startPoll,
                      key: const ValueKey('label'),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Messenger (Bewegung): wächst beim ersten Bauen herein, wenn [animate]
/// gesetzt ist; sonst steht das Kind sofort da.
class _GrowIn extends StatelessWidget {
  final bool animate;
  final Widget child;

  const _GrowIn({required this.animate, required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.medium),
      curve: Motion.curve,
      child: child,
      builder: (context, t, child) => ClipRect(
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: t,
          child: Opacity(opacity: t, child: child),
        ),
      ),
    );
  }
}
