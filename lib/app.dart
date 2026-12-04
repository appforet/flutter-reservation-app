import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reservation_app/core/layout/mobile_width_frame.dart';
import 'package:reservation_app/core/routing/app_router.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/theme/app_sizes.dart';
import 'package:reservation_app/core/theme/app_theme.dart';
import 'package:reservation_app/core/widgets/retry_button.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/presentation/demo_staff_notice.dart';
import 'package:reservation_app/features/auth/presentation/logout.dart';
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

/// 役割の読み込みと、お客さんのプロフィールの確かめ（と作成）が終わるまでは、
/// 画面の代わりに進行表示を出す（技術的な決定 28、#134 要件 28）。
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
      SessionFailed() => const _SessionFailedNavigator(),
      SignedOut() || SignedIn() => DemoStaffNoticeFrame(child: child),
    };
  }
}

/// 読み込めなかったときの画面を包むナビゲータ。
///
/// この画面はナビゲータ（Router）より上にあるので、ログアウトの確認のダイアログを
/// 出せるよう、この画面だけのナビゲータを置く。Router がないと端末の戻る（Android）を
/// 誰も受け取らないので、ここで受け取って確認を閉じる。
class _SessionFailedNavigator extends StatefulWidget {
  const _SessionFailedNavigator();

  @override
  State<_SessionFailedNavigator> createState() =>
      _SessionFailedNavigatorState();
}

class _SessionFailedNavigatorState extends State<_SessionFailedNavigator>
    with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// 確認を出していれば閉じる。出していなければ受け取らず、いつもどおりアプリを閉じる。
  @override
  Future<bool> didPopRoute() async {
    final navigator = _navigatorKey.currentState;
    if (navigator == null || !navigator.canPop()) return false;
    return navigator.maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: _navigatorKey,
      pages: const [MaterialPage<void>(child: _SessionFailedView())],
      onDidRemovePage: (_) {},
    );
  }
}

/// 役割（またはログイン状態）を読み込めなかったとき、またはプロフィールを確かめ
/// られなかった（作れなかった）ときの画面（要件 58、#134 要件 29）。
class _SessionFailedView extends ConsumerStatefulWidget {
  const _SessionFailedView();

  @override
  ConsumerState<_SessionFailedView> createState() => _SessionFailedViewState();
}

class _SessionFailedViewState extends ConsumerState<_SessionFailedView> {
  /// ログアウトの途中か。途中は「ログアウト」を押せないようにして、2 回ログアウトしない。
  var _loggingOut = false;

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    // 確認を待つ間にこの画面がなくなることがあるので、先に取り出しておく。
    final service = ref.read(authServiceProvider);
    try {
      await confirmAndLogout(
        context,
        anonymous: service.isAnonymousOrUnknown,
        logout: service.logout,
      );
    } finally {
      // ログアウトできたときは、振り分けでこの画面がなくなっている。
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSizes.loadFailedGap,
          children: [
            Text(l10n.loadFailed),
            RetryButton(
              buttonKey: SessionGateKeys.retry,
              // 失敗はログイン状態・役割・プロフィールの確かめと作成のどれからも
              // 来るので、すべてを読み直す（#134 要件 29）。
              onPressed: () => ref
                ..invalidate(authUserProvider)
                ..invalidate(userRoleProvider)
                ..invalidate(customerProfileSetupProvider),
            ),
            // 読み直しても失敗が続くときに、別のアカウントでやり直せるようにする。
            TextButton(
              key: SessionGateKeys.logout,
              onPressed: _loggingOut ? null : _logout,
              child: Text(l10n.logout),
            ),
          ],
        ),
      ),
    );
  }
}

/// テストから、進行表示と失敗の画面のボタンを見分けるための Key。
abstract final class SessionGateKeys {
  static const loading = Key('session.loading');
  static const retry = Key('session.retry');
  static const logout = Key('session.logout');
}
