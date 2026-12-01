// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:blick_core/blick_core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_controller.dart';
import '../state/session.dart';
import 'sign_in_screen.dart';
import 'summary/summary_screen.dart';

/// First-run sign-in with no account, the viewed account's reconnect screen
/// while it is signed out, and its summary while it is signed in. A change
/// of the viewed inbox closes every screen opened over the summary. Ctrl+Q
/// quits from any screen.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, required this.controller});

  final AppController controller;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  Inbox? _inbox;
  Session? _viewed;

  @override
  void initState() {
    super.initState();
    _inbox = widget.controller.inbox;
    _viewed = widget.controller.accounts.viewed;
    widget.controller.addListener(_changed);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final quit = widget.controller.onQuit;
    if (event is! KeyDownEvent ||
        quit == null ||
        event.logicalKey != LogicalKeyboardKey.keyQ ||
        !HardwareKeyboard.instance.isControlPressed) {
      return false;
    }
    quit();
    return true;
  }

  void _changed() {
    final inbox = widget.controller.inbox;
    final viewed = widget.controller.accounts.viewed;
    if (identical(inbox, _inbox) && identical(viewed, _viewed)) return;
    if (!identical(inbox, _inbox)) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    setState(() {
      _inbox = inbox;
      _viewed = viewed;
    });
  }

  @override
  Widget build(BuildContext context) => _inbox == null
      ? SignInScreen(
          accounts: widget.controller.accounts,
          session: _viewed,
          onRemove: (id) => unawaited(widget.controller.removeAccount(id)),
        )
      : SummaryScreen(controller: widget.controller);
}
