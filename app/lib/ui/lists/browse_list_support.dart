// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../brand.dart';
import '../summary/summary_theme.dart';

/// The chrome of a full-screen list: a title bar with a close button.
class BrowseScaffold extends StatelessWidget {
  const BrowseScaffold({
    super.key,
    required this.title,
    required this.onClose,
    required this.body,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final VoidCallback onClose;
  final Widget body;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      leading: IconButton(
        tooltip: AppLocalizations.of(context).close,
        icon: const Icon(Icons.close),
        onPressed: onClose,
      ),
      actions: actions,
      bottom: bottom,
    ),
    body: body,
  );
}

/// Loading, error, empty or content, in that order of precedence once
/// [items] is empty: a fetch that fails from empty shows the error rather
/// than a spinner.
class BrowseListContent<T> extends StatelessWidget {
  const BrowseListContent({
    super.key,
    required this.items,
    required this.isLoading,
    required this.failed,
    required this.failedText,
    required this.emptyText,
    required this.builder,
  });

  final List<T> items;
  final bool isLoading;
  final bool failed;
  final String failedText;
  final String emptyText;
  final Widget Function(List<T> items) builder;

  @override
  Widget build(BuildContext context) {
    if (items.isNotEmpty) return builder(items);
    if (failed) {
      return _Status(
        child: Text(
          failedText,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.warning),
        ),
      );
    }
    if (isLoading) return const _Status(child: CircularProgressIndicator());
    return _Status(
      child: Text(
        emptyText,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.mutedColor),
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(padding: const EdgeInsets.all(32), child: child),
  );
}

class ShowOlderRow extends StatelessWidget {
  const ShowOlderRow({
    super.key,
    required this.isLoading,
    required this.failed,
    required this.onPressed,
  });

  final bool isLoading;
  final bool failed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: isLoading
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : TextButton(
                onPressed: onPressed,
                child: Text(
                  failed ? l10n.couldNotLoadTryAgain : l10n.showOlder,
                  style: failed ? const TextStyle(color: Brand.warning) : null,
                ),
              ),
      ),
    );
  }
}

class StarredFilterButton extends StatelessWidget {
  const StarredFilterButton({
    super.key,
    required this.selected,
    required this.onPressed,
  });

  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context).starredSendersOnly,
    isSelected: selected,
    icon: const Icon(Icons.star_border),
    selectedIcon: Icon(Icons.star, color: context.accentColor),
    onPressed: onPressed,
  );
}
