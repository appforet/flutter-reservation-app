import 'package:flutter/material.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 仮置きの画面。上部バーの見出しと右上のメニューだけを置く。中身は各機能の作業項目で作る。
class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({required this.title, super.key});

  /// 上部バーの見出し。
  final String Function(AppLocalizations l10n) title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(title(l10n)),
        actions: const [AccountMenuButton()],
      ),
      body: Center(child: Text(l10n.placeholderMessage)),
    );
  }
}
