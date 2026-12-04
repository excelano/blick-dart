// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/app_localizations.dart';
import '../state/app_host.dart';
import 'app_root.dart';

class HostedApp extends StatelessWidget {
  const HostedApp({super.key, required this.host});

  final AppHost host;

  @override
  Widget build(BuildContext context) => BlickApp(
    frame: (navigator) => ListenableBuilder(
      listenable: host,
      builder: (context, _) => Column(
        children: [
          host.inSample
              ? _SampleBanner(onLeave: () => unawaited(host.leaveSample()))
              : const SizedBox.shrink(),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: host.inSample,
              child: navigator,
            ),
          ),
        ],
      ),
    ),
    home: ListenableBuilder(
      listenable: host,
      builder: (context, _) => _HostedRoot(host: host),
    ),
  );
}

class _HostedRoot extends StatefulWidget {
  const _HostedRoot({required this.host});

  final AppHost host;

  @override
  State<_HostedRoot> createState() => _HostedRootState();
}

class _HostedRootState extends State<_HostedRoot> {
  @override
  void didUpdateWidget(_HostedRoot oldWidget) {
    super.didUpdateWidget(oldWidget);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => AppRoot(
    key: ObjectKey(widget.host.controller),
    controller: widget.host.controller,
    onTrySample: () => unawaited(widget.host.trySample()),
  );
}

class _SampleBanner extends StatelessWidget {
  const _SampleBanner({required this.onLeave});

  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.sampleBanner,
                  style: TextStyle(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
              TextButton(onPressed: onLeave, child: Text(l10n.leaveSample)),
            ],
          ),
        ),
      ),
    );
  }
}
