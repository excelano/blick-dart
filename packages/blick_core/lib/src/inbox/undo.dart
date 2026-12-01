// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'dart:async';

/// The most recent reversible action, offered behind an Undo button.
class UndoableBulkAction {
  const UndoableBulkAction({
    required this.summary,
    required this.undo,
    this.count = 1,
    this.describe,
  });

  final String summary;
  final Future<void> Function() undo;

  /// How many items the action touched.
  final int count;

  /// The summary for any count, so undos of the same action in several
  /// accounts can show as one; null when the summary names one item.
  final String Function(int count)? describe;
}

/// A value that clears itself [lifetime] after it was last set, unless it is
/// replaced or cleared first. [onChange] runs after every change.
class ExpiringValue<T extends Object> {
  ExpiringValue(this._lifetime, this._delay, this._onChange);

  final Duration _lifetime;
  final Future<void> Function(Duration) _delay;
  final void Function() _onChange;
  T? _value;
  int _generation = 0;

  T? get value => _value;

  void set(T value) {
    _value = value;
    final generation = ++_generation;
    _onChange();
    unawaited(
      _delay(_lifetime).then((_) {
        if (generation != _generation) return;
        _value = null;
        _onChange();
      }),
    );
  }

  /// The value, cleared; null when there was none.
  T? take() {
    final value = _value;
    clear();
    return value;
  }

  void clear() {
    _generation++;
    if (_value == null) return;
    _value = null;
    _onChange();
  }
}
