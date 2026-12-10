import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_redirect.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/core/routing/signed_out_landing.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/core/widgets/app_icon.dart';
import 'package:reservation_app/core/widgets/app_tab_scaffold.dart';
import 'package:reservation_app/core/widgets/leave_guard.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/auth/presentation/signup_page.dart';
import 'package:reservation_app/features/auth/presentation/welcome_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/home/presentation/shop_page.dart';
import 'package:reservation_app/features/menu/presentation/menu_edit_page.dart';
import 'package:reservation_app/features/menu/presentation/staff_menus_page.dart';
import 'package:reservation_app/features/profile/presentation/profile_edit_page.dart';
import 'package:reservation_app/features/reservation/presentation/datetime_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/menu_selection_page.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_complete_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirm_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_confirmation.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_detail_page.dart';
import 'package:reservation_app/features/reservation/presentation/reservation_flow.dart';
import 'package:reservation_app/features/staff_home/presentation/staff_home_page.dart';
import 'package:reservation_app/features/staff_reservation/presentation/staff_reservations_page.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/presentation/schedule_page.dart';
import 'package:reservation_app/l10n/gen/app_localizations.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_router.g.dart';

/// 下部タブの Key（文言の変更で壊れないもの）。
abstract final class AppTabKeys {
  static const customerHome = Key('tab.customer.home');
  static const customerReserve = Key('tab.customer.reserve');
  static const customerShop = Key('tab.customer.shop');
  static const customerMypage = Key('tab.customer.mypage');
  static const staffHome = Key('tab.staff.home');
  static const staffReservations = Key('tab.staff.reservations');
  static const staffMenus = Key('tab.staff.menus');
  static const staffSchedule = Key('tab.staff.schedule');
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
  // 最後に決まったログイン状態が「ログインしていない」か（読み込み中・失敗は数えない）。
  var signedOut = session.value is SignedOut;
  ref
    ..listen(appSessionProvider, (previous, next) {
      // ログアウト・別の人のログイン・役割の変更では、予約の流れの選択を消す
      // （同じ端末を次に使う人に、前の人の選択を引き継がない）。
      if (!_isSameSignedInUser(previous, next)) {
        ref
          ..invalidate(reservationFlowProvider)
          ..invalidate(reservationConfirmationProvider);
      }
      switch (next) {
        case SignedOut():
          signedOut = true;
        case SignedIn():
          if (signedOut) {
            // ログインしていない人のお店の画面（`/welcome/shop`）が、ルールの反映前
            // などで営業時間・休業日を読めなかったとき、失敗した購読はログインしても
            // 読み直さない。ログインしたあとのホーム・お店に、その失敗を引き継がない
            // よう、ログインしていない状態からログインしたときだけ読み直させる。
            ref
              ..invalidate(businessHoursProvider)
              ..invalidate(closedDatesBetweenProvider);
          }
          signedOut = false;
          ref.read(signedOutLandingProvider.notifier).reset();
        case SessionLoading() || SessionFailed():
          break;
      }
      session.value = next;
    })
    ..onDispose(session.dispose);
  final signedOutRoutes = <RouteBase>[
    // ようこそと、その下のお店（下のタブなし。戻るでようこそに戻る。#87 要件 15）。
    GoRoute(
      path: AppRoutes.welcome,
      builder: (context, state) =>
          WelcomePage(key: AppPageKeys.of(AppRoutes.welcome)),
      routes: [
        GoRoute(
          path: _childPath(AppRoutes.welcomeShop, AppRoutes.welcome),
          builder: (context, state) =>
              WelcomeShopPage(key: AppPageKeys.of(AppRoutes.welcomeShop)),
        ),
      ],
    ),
    GoRoute(
      path: AppRoutes.login,
      builder: (context, state) => const LoginPage(),
    ),
    // 公開デモのビルドでも作る（登録はできない。#87 要件 26）。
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
          path: AppRoutes.shop,
          builder: (context, state) =>
              ShopPage(key: AppPageKeys.of(AppRoutes.shop)),
        ),
        GoRoute(
          path: AppRoutes.mypage,
          builder: (context, state) =>
              MyPage(key: AppPageKeys.of(AppRoutes.mypage)),
          routes: [
            GoRoute(
              path: _childPath(AppRoutes.mypageProfile, AppRoutes.mypage),
              builder: (context, state) => ProfileEditPage(
                key: AppPageKeys.of(AppRoutes.mypageProfile),
              ),
            ),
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
        path: AppRoutes.staffHome,
        builder: (context, state) =>
            StaffHomePage(key: AppPageKeys.of(AppRoutes.staffHome)),
      ),
      GoRoute(
        path: AppRoutes.staffReservations,
        builder: (context, state) => StaffReservationsPage(
          key: AppPageKeys.of(AppRoutes.staffReservations),
        ),
      ),
      GoRoute(
        path: AppRoutes.staffMenus,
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
      GoRoute(
        path: AppRoutes.staffSchedule,
        builder: (context, state) =>
            SchedulePage(key: AppPageKeys.of(AppRoutes.staffSchedule)),
      ),
    ]),
  ];
  final access = routeAccessOf({
    RouteAccess.signedOut: signedOutRoutes,
    RouteAccess.customer: customerRoutes,
    RouteAccess.staff: staffRoutes,
  });

  late final GoRouter router;
  // [navigate] で変わる画面を、ブラウザの履歴に、足さずに、いまの項目と置き換えて
  // 書かせる（Router.neglect）。開けない画面から移すときに使う。足すと、「戻る」の
  // たびに開けない項目に戻っては移されて、その前のページに戻れなくなる
  // （#233・#247・#255）。
  //
  // 画面（Navigator）がまだないとき（ログインの読み込み中は、アプリの外枠が
  // Router ごと外している）は、指示する相手がないので、描いたあと、Router が履歴に
  // 書く前に指示する（Router が書くのも描いたあとなので、[navigate] より先に予約して、
  // Router より先に指示が届くようにする）。
  void replacingHistory(VoidCallback navigate) {
    final context = router.routerDelegate.navigatorKey.currentContext;
    if (context != null) {
      Router.neglect(context, navigate);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = router.routerDelegate.navigatorKey.currentContext;
      if (context != null) Router.neglect(context, () {});
    });
    navigate();
  }

  router = GoRouter(
    initialLocation: AppRoutes.welcome,
    refreshListenable: session,
    // 古い URL は、役割での振り分けの前に新しい URL に置き換える（#87 の技術的な決定 5）。
    // 置き換えた先で、もう一度この振り分けを通る。
    redirect: (context, state) {
      final location =
          legacyRedirectFor(state.uri) ??
          redirectFor(
            access: access[state.fullPath],
            session: session.value,
            fullPath: state.fullPath,
            reserveProgress: _reserveProgressOf(
              ref.read(reservationFlowProvider),
            ),
            signedOutLocation: ref.read(signedOutLandingProvider),
          );
      // 振り分けで移すときは、どれも、開けない URL から移すので、履歴に足さない。
      // ブラウザの「戻る」で、ログアウトのあとのお客さんの画面や、完了のあとの
      // 予約の流れの日時選択などの履歴に戻したときに、ここを通る（#247・#255）。
      // ログイン・ログアウトで移すときも、移る前の画面の項目と置き換わる。
      //
      // 置き換えの指示は、次に履歴へ書くとき（描画のあと）に消える。go_router は、
      // redirect を URL の解釈の中だけで呼び、その直後に Router が必ず描き直すので、
      // 関係のない次の移動には残らない（go_router 17.2.3。版を上げて順番が変わると
      // 残るので、テスト「開けない履歴に戻したあとの、ふつうの移動は、履歴に足す」で
      // 確かめている）。
      if (location != null) replacingHistory(() {});
      return location;
    },
    // 一覧にない URL は redirect で移すので、ここは役割の読み込み中にしか使わない
    // （読み込み中は、アプリの外枠が進行表示を出している）。
    errorBuilder: (context, state) => const Scaffold(),
    routes: [...signedOutRoutes, ...customerRoutes, ...staffRoutes],
  );
  // ブラウザの「戻る」「進む」で履歴から戻した重なりに、今は開けない予約の流れの
  // 画面（完了のあとの内容の確認など）が積まれていたら、メニュー選択に移す（#233）。
  // redirect は URL しか見ず、積んだ画面（push）の URL は通らないため。
  void redirectTop() {
    if (router.routerDelegate.currentConfiguration.isEmpty) return;
    final location = redirectForTop(
      topFullPath: router.state.fullPath,
      reserveProgress: _reserveProgressOf(ref.read(reservationFlowProvider)),
    );
    if (location == null) return;
    replacingHistory(() => router.go(location));
  }

  router.routerDelegate.addListener(redirectTop);
  ref.onDispose(() {
    router.routerDelegate.removeListener(redirectTop);
    router.dispose();
  });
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
  AppIconGlyph glyph,
  String Function(AppLocalizations l10n) label,
});

/// お客さんの下部タブ「ホーム」「予約する」「お店」「マイページ」（#87 要件 8、技術的な決定 5）。
final List<_TabDefinition> _customerTabs = [
  (
    location: AppRoutes.home,
    key: AppTabKeys.customerHome,
    glyph: AppIconGlyph.home,
    label: (l10n) => l10n.homeTitle,
  ),
  (
    location: AppRoutes.reserve,
    key: AppTabKeys.customerReserve,
    glyph: AppIconGlyph.calendar,
    label: (l10n) => l10n.reserveTitle,
  ),
  (
    location: AppRoutes.shop,
    key: AppTabKeys.customerShop,
    glyph: AppIconGlyph.shop,
    label: (l10n) => l10n.shopTitle,
  ),
  (
    location: AppRoutes.mypage,
    key: AppTabKeys.customerMypage,
    glyph: AppIconGlyph.person,
    label: (l10n) => l10n.mypageTitle,
  ),
];

/// スタッフの下部タブ「ホーム」「予約」「メニュー」「店舗」（#87 要件 9・10、
/// 技術的な決定 5）。「店舗」は、お店情報の編集を作るまでは営業時間・予約枠を開く。
final List<_TabDefinition> _staffTabs = [
  (
    location: AppRoutes.staffHome,
    key: AppTabKeys.staffHome,
    glyph: AppIconGlyph.home,
    label: (l10n) => l10n.homeTitle,
  ),
  (
    location: AppRoutes.staffReservations,
    key: AppTabKeys.staffReservations,
    glyph: AppIconGlyph.calendar,
    label: (l10n) => l10n.staffTabReservations,
  ),
  (
    location: AppRoutes.staffMenus,
    key: AppTabKeys.staffMenus,
    glyph: AppIconGlyph.list,
    label: (l10n) => l10n.staffTabMenus,
  ),
  (
    location: AppRoutes.staffSchedule,
    key: AppTabKeys.staffSchedule,
    glyph: AppIconGlyph.shop,
    label: (l10n) => l10n.staffTabSchedule,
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
///
/// タブを押したとき、開いている画面が「離れてよいか」の確かめ（[LeaveGuard]）を
/// 置いていれば、先に確かめ、よいときだけ移る（#134 技術的な決定 8）。今選ばれている
/// タブを押したときも、その下の画面にいれば同じ（そのタブの最初の画面に戻る操作なので）。
/// タブの最初の画面にいるとき（今いる場所がタブの行き先と同じとき）は、確かめない
/// （押しても同じ画面のまま作り直されないので、離れる操作ではない。#281 技術的な決定 6・L10）。
class _TabShell extends StatefulWidget {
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
  State<_TabShell> createState() => _TabShellState();
}

class _TabShellState extends State<_TabShell> {
  final _leaveGuards = LeaveGuardRegistry();

  /// [location] のタブの最初の画面に移る。
  void _go(String location) {
    widget.onTabSelected?.call(location);
    context.go(location);
  }

  Future<void> _goAfterCheck(LeaveCheck check, String location) async {
    if (!await check() || !mounted) return;
    _go(location);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final _TabShell(:tabs, :location, :child) = widget;
    // タブの URL か、その下の URL のときに、そのタブを選ぶ。
    bool isUnder(String parent) =>
        location == parent || location.startsWith('$parent/');
    final selected = tabs.indexWhere((tab) => isUnder(tab.location));
    return AppTabScaffold(
      destinations: [
        for (final tab in tabs)
          AppTabDestination(
            key: tab.key,
            glyph: tab.glyph,
            label: tab.label(l10n),
          ),
      ],
      selectedIndex: selected < 0 ? 0 : selected,
      onSelected: (index) {
        final location = tabs[index].location;
        // 確かめる画面がないとき・タブの最初の画面にいるときは、今までどおり、すぐに移る。
        switch (location == widget.location ? null : _leaveGuards.check) {
          case final check?:
            unawaited(_goAfterCheck(check, location));
          case null:
            _go(location);
        }
      },
      child: LeaveGuardScope(registry: _leaveGuards, child: child),
    );
  }
}
