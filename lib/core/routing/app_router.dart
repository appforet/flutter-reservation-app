import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/routing/app_redirect.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/widgets/app_tab_scaffold.dart';
import 'package:reservation_app/core/widgets/placeholder_page.dart';
import 'package:reservation_app/features/auth/presentation/app_session_provider.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_router.g.dart';

/// 下部タブの Key（文言の変更で壊れないもの）。
abstract final class AppTabKeys {
  static const customerHome = Key('tab.customer.home');
  static const customerReserve = Key('tab.customer.reserve');
  static const customerReservations = Key('tab.customer.reservations');
  static const staffReservations = Key('tab.staff.reservations');
  static const staffSettings = Key('tab.staff.settings');
}

/// 画面の Key。仮置きの画面を見分けるために使う。
abstract final class AppPageKeys {
  static Key of(String location) => ValueKey('page:$location');
}

/// 画面のつながり。行き先の振り分けは [redirectFor] の 1 か所で行う（技術的な決定 28）。
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final session = ValueNotifier<AppSession>(ref.read(appSessionProvider));
  ref
    ..listen(appSessionProvider, (_, next) => session.value = next)
    ..onDispose(session.dispose);
  final signupEnabled = ref.read(appEnvironmentProvider).useEmulator;

  final router = GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: session,
    redirect: (context, state) => redirectFor(
      path: state.uri.path,
      session: session.value,
      signupEnabled: signupEnabled,
    ),
    // 一覧にない URL は redirect で移すので、ここは役割の読み込み中にしか使わない
    // （読み込み中は、アプリの外枠が進行表示を出している）。
    errorBuilder: (context, state) => const Scaffold(),
    routes: [
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        builder: (context, state) => const SignupPage(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            _CustomerShell(location: state.uri.path, child: child),
        routes: [
          _placeholder(AppRoutes.home, (l10n) => l10n.homeTitle),
          _placeholder(
            AppRoutes.reserve,
            (l10n) => l10n.reserveTitle,
            routes: [
              for (final path in [
                AppRoutes.reserveDatetime,
                AppRoutes.reserveConfirm,
                AppRoutes.reserveComplete,
              ])
                _placeholder(
                  path,
                  (l10n) => l10n.reserveTitle,
                  relativeTo: AppRoutes.reserve,
                ),
            ],
          ),
          _placeholder(
            AppRoutes.reservations,
            (l10n) => l10n.reservationsTitle,
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) =>
            _StaffShell(location: state.uri.path, child: child),
        routes: [
          _placeholder(
            AppRoutes.staffReservations,
            (l10n) => l10n.reservationsTitle,
          ),
          _placeholder(
            AppRoutes.staffSettings,
            (l10n) => l10n.settingsTitle,
            routes: [
              _placeholder(
                AppRoutes.staffHours,
                (l10n) => l10n.businessHoursTitle,
                relativeTo: AppRoutes.staffSettings,
              ),
              _placeholder(
                AppRoutes.staffClosedDays,
                (l10n) => l10n.closedDaysTitle,
                relativeTo: AppRoutes.staffSettings,
              ),
              _placeholder(
                AppRoutes.staffMenus,
                (l10n) => l10n.menusTitle,
                relativeTo: AppRoutes.staffSettings,
                routes: [
                  _placeholder(
                    AppRoutes.staffMenuNew,
                    (l10n) => l10n.menuNewTitle,
                    relativeTo: AppRoutes.staffMenus,
                  ),
                  GoRoute(
                    path: ':menuId',
                    builder: (context, state) => PlaceholderPage(
                      key: AppPageKeys.of(
                        AppRoutes.staffMenuEdit(
                          state.pathParameters['menuId']!,
                        ),
                      ),
                      title: (l10n) => l10n.menuEditTitle,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}

/// 仮置きの画面の経路。[relativeTo] があれば、その下の経路として書く。
GoRoute _placeholder(
  String location,
  String Function(AppLocalizations l10n) title, {
  String? relativeTo,
  List<RouteBase> routes = const [],
}) => GoRoute(
  path: relativeTo == null
      ? location
      : location.substring(relativeTo.length + 1),
  builder: (context, state) =>
      PlaceholderPage(key: AppPageKeys.of(location), title: title),
  routes: routes,
);

/// お客さんの下部タブ「ホーム」「予約する」「予約一覧」（#33 要件 1）。
class _CustomerShell extends StatelessWidget {
  const _CustomerShell({required this.location, required this.child});

  static const List<String> _roots = [
    AppRoutes.home,
    AppRoutes.reserve,
    AppRoutes.reservations,
  ];

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppTabScaffold(
      destinations: [
        AppTabDestination(
          key: AppTabKeys.customerHome,
          icon: Icons.home_outlined,
          label: l10n.homeTitle,
        ),
        AppTabDestination(
          key: AppTabKeys.customerReserve,
          icon: Icons.edit_calendar_outlined,
          label: l10n.reserveTitle,
        ),
        AppTabDestination(
          key: AppTabKeys.customerReservations,
          icon: Icons.list,
          label: l10n.reservationsTitle,
        ),
      ],
      selectedIndex: _selectedTabIndex(_roots, location),
      onSelected: (index) => context.go(_roots[index]),
      child: child,
    );
  }
}

/// スタッフの下部タブ「予約一覧」「設定」。
class _StaffShell extends StatelessWidget {
  const _StaffShell({required this.location, required this.child});

  static const List<String> _roots = [
    AppRoutes.staffReservations,
    AppRoutes.staffSettings,
  ];

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppTabScaffold(
      destinations: [
        AppTabDestination(
          key: AppTabKeys.staffReservations,
          icon: Icons.list,
          label: l10n.reservationsTitle,
        ),
        AppTabDestination(
          key: AppTabKeys.staffSettings,
          icon: Icons.tune,
          label: l10n.settingsTitle,
        ),
      ],
      selectedIndex: _selectedTabIndex(_roots, location),
      onSelected: (index) => context.go(_roots[index]),
      child: child,
    );
  }
}

/// [location] が属するタブの番号。タブの URL か、その下の URL のときに選ぶ。
int _selectedTabIndex(List<String> roots, String location) {
  final index = roots.indexWhere(
    (root) => location == root || location.startsWith('$root/'),
  );
  return index < 0 ? 0 : index;
}
