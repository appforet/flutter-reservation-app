import 'package:flutter/material.dart';
import 'package:reservation_app/core/layout/mobile_width_frame.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// アプリの根元のウィジェット。
class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) =>
          MobileWidthFrame(child: child ?? const SizedBox.shrink()),
      home: const _PlaceholderPage(),
    );
  }
}

/// 仮の画面。ルーティングと各画面は後の作業項目で作る。
class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Center(child: Text(l10n.placeholderMessage)),
    );
  }
}
