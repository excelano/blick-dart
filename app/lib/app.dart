// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'ui/brand.dart';

const appName = 'Blick';

class BlickApp extends StatelessWidget {
  const BlickApp({super.key, required this.home, this.banner});

  final Widget home;

  final Widget? banner;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    debugShowCheckedModeBanner: false,
    theme: Brand.lightTheme(),
    darkTheme: Brand.darkTheme(),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
    builder: banner == null
        ? null
        : (context, navigator) => Column(
            children: [
              banner!,
              Expanded(child: navigator!),
            ],
          ),
  );
}
