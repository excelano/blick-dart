// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:material_ui/material_ui.dart';

abstract final class Brand {
  static const navy = Color(0xFF0D2D5B);
  static const navyDarker = Color(0xFF06142A);
  static const navyLifted = Color(0xFF1B427A);
  static const cyan = Color(0xFF00ADEE);
  static const cyanDim = Color(0xFF0072A4);
  static const muted = Color(0xFF6A8899);
  static const warning = Color(0xFFF08C00);

  static ThemeData lightTheme() => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: cyan,
      primary: cyanDim,
      brightness: Brightness.light,
    ),
  );

  static ThemeData darkTheme() => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: cyan,
      primary: cyan,
      surface: navyDarker,
      surfaceContainerHigh: navy,
      surfaceContainerHighest: navyLifted,
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: navyDarker,
  );
}
