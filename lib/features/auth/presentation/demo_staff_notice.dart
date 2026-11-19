import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/domain/demo_staff_account.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// デモ用スタッフアカウントでログインしている間、画面の最上部（上部バーの上）に
/// 案内の帯を出す（要件 11、画面に共通の決まり 3）。
class DemoStaffNoticeFrame extends ConsumerWidget {
  const DemoStaffNoticeFrame({required this.child, super.key});

  static const noticeKey = Key('demoStaffNotice');

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDemoStaff = switch (ref.watch(appSessionProvider)) {
      SignedIn(:final user) => user.email == DemoStaffAccount.email,
      _ => false,
    };
    final theme = Theme.of(context);
    // 帯の出し入れで下の画面（Router）が作り直されないよう、木の形はいつも同じにする。
    return Column(
      children: [
        if (isDemoStaff)
          Material(
            key: noticeKey,
            color: theme.colorScheme.tertiaryContainer,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context).demoStaffNotice,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.5,
                          color: theme.colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          // 帯があるときは、上の余白（ステータスバー）を帯が使うので、下の画面には渡さない。
          child: MediaQuery.removePadding(
            context: context,
            removeTop: isDemoStaff,
            child: child,
          ),
        ),
      ],
    );
  }
}
