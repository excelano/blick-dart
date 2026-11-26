// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

import '../brand.dart';

extension SummaryColors on BuildContext {
  ColorScheme get _scheme => Theme.of(this).colorScheme;

  Color get mutedColor => _scheme.brightness == Brightness.dark
      ? Brand.muted
      : _scheme.onSurfaceVariant;

  Color get accentColor => _scheme.primary;

  Color get cardColor => _scheme.surfaceContainerHigh;

  Color get strongTextColor => _scheme.onSurface;
}
