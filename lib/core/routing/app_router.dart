import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/routing/app_redirect.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_tab_scaffold.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_page.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_page.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_controller.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_page.dart';
import 'package:reservation_app/features/store_settings/presentation/business_hours_page.dart';
import 'package:reservation_app/features/store_settings/presentation/closed_days_page.dart';
import 'package:reservation_app/features/store_settings/presentation/settings_page.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_router.g.dart';

/// 下部タブの Key（文言の変更で壊れないもの）。
abstract final class AppTabKeys {
  static const customerHome = Key('tab.customer.home');
  static const customerReserve = Key('tab.customer.reserve');
  static const customerMypage = Key('tab.customer.mypage');
  static const staffReservations = Key('tab.staff.reservations');
  static const staffSettings = Key('tab.staff.settings');
}

/// 画面の Key。仮置きの画面を見分けるために使う。
abstract final class AppPageKeys {
  static Key of(String location) => ValueKey('page:$location');
}

/// 画面のつながり。行き先の振り分けは [redirectFor] の 1 か所で行う（技術的な決定 28）。
///
/// 開ける人は、経路をどの一覧（ログインしていない人・お客さん・スタッフ）に
/// 置いたかで決まる（[routeAccessOf]）。
@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final session = ValueNotifier<AppSession>(ref.read(appSessionProvider));
  ref
    ..listen(appSessionProvider, (previous, next) {
      // ログアウト・別の人のログイン・役割の変更では、予約の流れの選択を消す
      // （同じ端末を次に使う人に、前の人の選択を引き継がない）。
      if (!_isSameSignedInUser(previous, next)) {
        ref
          ..invalidate(reservationFlowProvider)
          ..invalidate(reservationConfirmControllerProvider);
      }
      session.value = next;
    })
    ..onDispose(session.dispose);
  // 公開デモ用のビルドでは、新規登録の経路を作らない（一覧にない URL になる）。
  final signupEnabled = ref.read(appEnvironmentProvider).useEmulator;

  final signedOutRoutes = <RouteBase>[
    GoRoute(
      path: AppRoutes.login,
      builder: (context, state) => const LoginPage(),
    ),
    if (signupEnabled)
      GoRoute(
        path: AppRoutes.signup,
        builder: (context, state) => const SignupPage(),
      ),
  ];
  final customerRoutes = <RouteBase>[
    _tabShell(
      _customerTabs,
      [
        GoRoute(
          path: AppRoutes.home,
          builder: (context, state) =>
              HomePage(key: AppPageKeys.of(AppRoutes.home)),
        ),
        GoRoute(
          path: AppRoutes.reserve,
          pageBuilder: (context, state) {
            // ホームのメニューのカードから選んだメニュー（要件 66、技術的な決定 25）。
            final menuId =
                state.uri.queryParameters[AppRoutes.reserveMenuIdParameter];
            final child = MenuSelectionPage(
              key: AppPageKeys.of(AppRoutes.reserve),
              menuId: menuId,
            );
            // メニューを受け取ったときは、メニュー選択を動かさずに出し、その上に
            // 日時選択だけを動かして出す（画面の切り替わりを 1 回にする。#75）。
            return menuId == null
                ? MaterialPage<void>(
                    key: state.pageKey,
                    restorationId: state.pageKey.value,
                    child: child,
                  )
                : NoTransitionPage<void>(
                    key: state.pageKey,
                    restorationId: state.pageKey.value,
                    child: child,
                  );
          },
          routes: [
            GoRoute(
              path: _childPath(AppRoutes.reserveDatetime, AppRoutes.reserve),
              builder: (context, state) => DatetimeSelectionPage(
                key: AppPageKeys.of(AppRoutes.reserveDatetime),
                // 確定の時点で埋まっていたときに、その日を含む週を開く（#33 要件 40）。
                initialDate: switch (state.extra) {
                  final JstDate date => date,
                  _ => null,
                },
              ),
            ),
            GoRoute(
              path: _childPath(AppRoutes.reserveConfirm, AppRoutes.reserve),
              builder: (context, state) => ReservationConfirmPage(
                key: AppPageKeys.of(AppRoutes.reserveConfirm),
              ),
            ),
            GoRoute(
              path: _childPath(AppRoutes.reserveComplete, AppRoutes.reserve),
              builder: (context, state) => ReservationCompletePage(
                key: AppPageKeys.of(AppRoutes.reserveComplete),
              ),
            ),
          ],
        ),
        GoRoute(
          path: AppRoutes.mypage,
          builder: (context, state) =>
              MyPage(key: AppPageKeys.of(AppRoutes.mypage)),
          routes: [
            GoRoute(
              path: AppRoutes.reservationDetailPath,
              builder: (context, state) {
                final reservationId =
                    state.pathParameters[AppRoutes.reservationIdParameter]!;
                return ReservationDetailPage(
                  key: AppPageKeys.of(
                    AppRoutes.reservationDetail(reservationId),
                  ),
                  reservationId: reservationId,
                );
              },
            ),
          ],
        ),
      ],
      // 「予約する」タブを押したら、メニュー選択からやり直す（要件 29）。
      onTabSelected: (location) {
        if (location == AppRoutes.reserve) {
          ref.invalidate(reservationFlowProvider);
        }
      },
    ),
  ];
  final staffRoutes = <RouteBase>[
    _tabShell(_staffTabs, [
      GoRoute(
        path: AppRoutes.staffReservations,
        builder: (context, state) => StaffReservationsPage(
          key: AppPageKeys.of(AppRoutes.staffReservations),
        ),
      ),
      GoRoute(
        path: AppRoutes.staffSettings,
        builder: (context, state) =>
            SettingsPage(key: AppPageKeys.of(AppRoutes.staffSettings)),
        routes: [
          GoRoute(
            path: _childPath(AppRoutes.staffHours, AppRoutes.staffSettings),
            builder: (context, state) =>
                BusinessHoursPage(key: AppPageKeys.of(AppRoutes.staffHours)),
          ),
          GoRoute(
            path: _childPath(
              AppRoutes.staffClosedDays,
              AppRoutes.staffSettings,
            ),
            builder: (context, state) =>
                ClosedDaysPage(key: AppPageKeys.of(AppRoutes.staffClosedDays)),
          ),
          GoRoute(
            path: _childPath(AppRoutes.staffMenus, AppRoutes.staffSettings),
            builder: (context, state) =>
                StaffMenusPage(key: AppPageKeys.of(AppRoutes.staffMenus)),
            routes: [
              // `new` を `:menuId` より先に書く（`new` をメニューの ID として読まない）。
              GoRoute(
                path: _childPath(AppRoutes.staffMenuNew, AppRoutes.staffMenus),
                builder: (context, state) => MenuEditPage(
                  key: AppPageKeys.of(AppRoutes.staffMenuNew),
                  menuId: null,
                ),
              ),
              GoRoute(
                path: ':menuId',
                builder: (context, state) {
                  final menuId = state.pathParameters['menuId']!;
                  return MenuEditPage(
                    key: AppPageKeys.of(AppRoutes.staffMenuEdit(menuId)),
                    menuId: menuId,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    ]),
  ];
  final access = routeAccessOf({
    RouteAccess.signedOut: signedOutRoutes,
    RouteAccess.customer: customerRoutes,
    RouteAccess.staff: staffRoutes,
  });

  final router = GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: session,
    // 古い URL は、役割での振り分けの前に新しい URL に置き換える（技術的な決定 5）。
    // 置き換えた先で、もう一度この振り分けを通る。
    redirect: (context, state) =>
        legacyLocationOf(state.uri.path) ??
        redirectFor(
          access: access[state.fullPath],
          session: session.value,
          fullPath: state.fullPath,
          reserveProgress: _reserveProgressOf(
            ref.read(reservationFlowProvider),
          ),
        ),
    // 一覧にない URL は redirect で移すので、ここは役割の読み込み中にしか使わない
    // （読み込み中は、アプリの外枠が進行表示を出している）。
    errorBuilder: (context, state) => const Scaffold(),
    routes: [...signedOutRoutes, ...customerRoutes, ...staffRoutes],
  );
  ref.onDispose(router.dispose);
  return router;
}

/// [previous] と [next] が、どちらも同じ人が同じ役割でログインしている状態か。
bool _isSameSignedInUser(AppSession? previous, AppSession next) =>
    previous is SignedIn &&
    next is SignedIn &&
    previous.user.uid == next.user.uid &&
    previous.role == next.role;

/// 予約の流れで、どこまで進んだか。
ReserveProgress _reserveProgressOf(ReservationDraft draft) =>
    switch ((draft.menu, draft.startAt)) {
      _ when draft.completed => ReserveProgress.completed,
      (null, _) => ReserveProgress.none,
      (_, null) => ReserveProgress.menu,
      _ => ReserveProgress.dateTime,
    };

/// [parent] の下の経路として書くときの、[location] の相対の path。
String _childPath(String location, String parent) =>
    location.substring(parent.length + 1);

/// 下部タブの 1 つ分の定義。
typedef _TabDefinition = ({
  String location,
  Key key,
  IconData icon,
  String Function(AppLocalizations l10n) label,
});

/// お客さんの下部タブ「ホーム」「予約する」「マイページ」（#33 要件 1、技術的な決定 5）。
final List<_TabDefinition> _customerTabs = [
  (
    location: AppRoutes.home,
    key: AppTabKeys.customerHome,
    icon: Icons.home_outlined,
    label: (l10n) => l10n.homeTitle,
  ),
  (
    location: AppRoutes.reserve,
    key: AppTabKeys.customerReserve,
    icon: Icons.edit_calendar_outlined,
    label: (l10n) => l10n.reserveTitle,
  ),
  (
    location: AppRoutes.mypage,
    key: AppTabKeys.customerMypage,
    icon: Icons.person_outline_rounded,
    label: (l10n) => l10n.mypageTitle,
  ),
];

/// スタッフの下部タブ「予約一覧」「設定」。
final List<_TabDefinition> _staffTabs = [
  (
    location: AppRoutes.staffReservations,
    key: AppTabKeys.staffReservations,
    icon: Icons.list,
    label: (l10n) => l10n.reservationsTitle,
  ),
  (
    location: AppRoutes.staffSettings,
    key: AppTabKeys.staffSettings,
    icon: Icons.tune,
    label: (l10n) => l10n.settingsTitle,
  ),
];

/// [tabs] の下部タブを持つ外枠（シェル）の経路。
///
/// [onTabSelected] は、タブを押して、そのタブの最初の画面に移る前に呼ぶ。
ShellRoute _tabShell(
  List<_TabDefinition> tabs,
  List<RouteBase> routes, {
  ValueChanged<String>? onTabSelected,
}) => ShellRoute(
  builder: (context, state, child) => _TabShell(
    tabs: tabs,
    location: state.uri.path,
    onTabSelected: onTabSelected,
    child: child,
  ),
  routes: routes,
);

/// 下部タブのある画面の外枠。タブを押すと、そのタブの最初の画面に移る。
class _TabShell extends StatelessWidget {
  const _TabShell({
    required this.tabs,
    required this.location,
    required this.onTabSelected,
    required this.child,
  });

  final List<_TabDefinition> tabs;
  final String location;
  final ValueChanged<String>? onTabSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // タブの URL か、その下の URL のときに、そのタブを選ぶ。
    final selected = tabs.indexWhere(
      (tab) =>
          location == tab.location || location.startsWith('${tab.location}/'),
    );
    return AppTabScaffold(
      destinations: [
        for (final tab in tabs)
          AppTabDestination(
            key: tab.key,
            icon: tab.icon,
            label: tab.label(l10n),
          ),
      ],
      selectedIndex: selected < 0 ? 0 : selected,
      onSelected: (index) {
        onTabSelected?.call(tabs[index].location);
        context.go(tabs[index].location);
      },
      child: child,
    );
  }
}
