// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

/// Who a channel's new-message nudge fires for. Starred senders is the
/// default: a nudge for every message is noise.
enum NudgeScope {
  off('Off'),
  starred('Starred senders'),
  everyone('Everyone');

  const NudgeScope(this.label);

  final String label;

  static const defaultScope = starred;

  /// The scope stored under [name], or [defaultScope] when unset or unknown.
  static NudgeScope fromName(String? name) =>
      values.asNameMap()[name] ?? defaultScope;
}
