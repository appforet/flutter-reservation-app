import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/layout/mobile_width_frame.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
import 'package:reservation_app/features/auth/presentation/demo_staff_notice.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';

/// アプリの根元のウィジェット。
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) => MobileWidthFrame(
        child: _SessionGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// 役割の読み込みが終わるまでは、画面の代わりに進行表示を出す（技術的な決定 28）。
///
/// 読み込み中は行き先が決まっていないので、役割に合わない画面を作らないよう、
/// 画面（[child]）そのものを組み立てない。
class _SessionGate extends ConsumerWidget {
  const _SessionGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(appSessionProvider);
    return switch (session) {
      SessionLoading() => const Scaffold(
        key: SessionGateKeys.loading,
        body: Center(child: CircularProgressIndicator()),
      ),
      SessionFailed() => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              Text(AppLocalizations.of(context).loadFailed),
              OutlinedButton(
                key: SessionGateKeys.retry,
                // 失敗はログイン状態と役割のどちらからも来るので、両方を読み直す。
                onPressed: () => ref
                  ..invalidate(authUserProvider)
                  ..invalidate(userRoleProvider),
                child: Text(AppLocalizations.of(context).retry),
              ),
            ],
          ),
        ),
      ),
      SignedOut() || SignedIn() => DemoStaffNoticeFrame(child: child),
    };
  }
}

/// テストから、進行表示と再試行のボタンを見分けるための Key。
abstract final class SessionGateKeys {
  static const loading = Key('session.loading');
  static const retry = Key('session.retry');
}
