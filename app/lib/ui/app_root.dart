// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../state/app_controller.dart';
import 'sign_in_screen.dart';
import 'summary/summary_screen.dart';

/// Sign-in while there is no inbox, the summary while there is one. Losing
/// the inbox closes every screen opened over the summary. Ctrl+Q quits from
/// any screen.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key, required this.controller});

  final AppController controller;

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool _signedIn = false;

  @override
  void initState() {
    super.initState();
    _signedIn = widget.controller.inbox != null;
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
    final signedIn = widget.controller.inbox != null;
    if (signedIn == _signedIn) return;
    if (!signedIn) Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _signedIn = signedIn);
  }

  @override
  Widget build(BuildContext context) => _signedIn
      ? SummaryScreen(controller: widget.controller)
      : SignInScreen(
          session: widget.controller.session,
          settings: widget.controller.settings,
        );
}
