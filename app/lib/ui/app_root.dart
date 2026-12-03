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

/// First-run sign-in with no account, the summary while the workday shown
/// has an open inbox, and otherwise the viewed account's reconnect screen,
/// or the first account's while viewing all. A change of view, or the
/// workday opening or closing, closes every screen opened over the summary;
/// the merged workday being rebuilt as accounts sign in or out does not.
/// Ctrl+Q quits from any screen.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, required this.controller, this.onTrySample});

  final AppController controller;

  final VoidCallback? onTrySample;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  Workday? _workday;
  Session? _reconnect;
  Object? _view;

  @override
  void initState() {
    super.initState();
    _workday = widget.controller.workday;
    _reconnect = _accountToReconnect;
    _view = _currentView;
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

  Session? get _accountToReconnect {
    final accounts = widget.controller.accounts;
    return accounts.viewed ?? accounts.sessions.firstOrNull;
  }

  /// All accounts, or the one account viewed.
  Object? get _currentView {
    final accounts = widget.controller.accounts;
    return accounts.viewingAll ? AccountList.allAccountsView : accounts.viewed;
  }

  void _changed() {
    final workday = widget.controller.workday;
    final session = _accountToReconnect;
    final view = _currentView;
    if (!identical(view, _view) || (workday == null) != (_workday == null)) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    _view = view;
    if (identical(workday, _workday) && identical(session, _reconnect)) return;
    setState(() {
      _workday = workday;
      _reconnect = session;
    });
  }

  @override
  Widget build(BuildContext context) => _workday == null
      ? SignInScreen(
          accounts: widget.controller.accounts,
          session: _reconnect,
          onRemove: (id) => unawaited(widget.controller.removeAccount(id)),
          onTrySample: widget.controller.accounts.sessions.isEmpty
              ? widget.onTrySample
              : null,
        )
      : SummaryScreen(controller: widget.controller);
}
