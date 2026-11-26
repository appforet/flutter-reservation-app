import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/widgets/snack_bar_inset.dart';
import 'package:reservation_app/features/auth/presentation/account_menu_button.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// 設定の項目一覧の Key（文言の変更で壊れないもの）。
abstract final class SettingsKeys {
  /// 営業時間・予約枠の行。
  static const schedule = Key('settings.schedule');
  static const menus = Key('settings.menus');
}

/// 設定の項目一覧（`/staff/settings`、要件 43）。
///
/// 「営業時間・予約枠」「メニュー」の 2 行を並べ、それぞれの設定の画面に進む。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        actions: const [AccountMenuButton()],
      ),
      body: ListView(
        // 下は、MediaQuery の下の余白（下のタブの中では 0）を空ける。
        padding: EdgeInsets.only(
          top: 8,
          bottom: MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _SettingsItem(
            key: SettingsKeys.schedule,
            icon: Icons.schedule,
            label: l10n.scheduleTitle,
            location: AppRoutes.staffSchedule,
          ),
          _SettingsItem(
            key: SettingsKeys.menus,
            icon: Icons.notes,
            label: l10n.settingsMenusItem,
            location: AppRoutes.staffMenus,
          ),
          // 通知が出ている間も、いちばん下まで通知の上に出せる（#56）。
          const SnackBarInsetSpacer(),
        ],
      ),
    );
  }
}

/// 設定の項目の 1 行。押すと [location] に進む。
class _SettingsItem extends StatelessWidget {
  const _SettingsItem({
    required this.icon,
    required this.label,
    required this.location,
    super.key,
  });

  final IconData icon;
  final String label;
  final String location;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: ListTile(
        minTileHeight: 64,
        leading: Icon(icon, color: colors.onSurfaceVariant),
        title: Text(label, style: const TextStyle(fontSize: 16)),
        trailing: Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
        onTap: () => context.go(location),
      ),
    );
  }
}
