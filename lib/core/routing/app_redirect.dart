import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

/// 画面を開ける人（要件 66 の「開ける人」の列）。
enum RouteAccess {
  /// ログインしていない人。
  signedOut,

  /// お客さん。
  customer,

  /// スタッフ。
  staff,
}

/// 経路の木から、URL の形（`GoRouterState.fullPath`、例:
/// `/staff/settings/menus/:menuId`）ごとの開ける人を求める。
///
/// 開ける人は経路の定義の置き場所で決まるので、経路を足すと自動で表に入る。
/// 同じ形の URL が 2 か所にあるときは、定義の誤りなので [StateError] を投げる。
Map<String, RouteAccess> routeAccessOf(
  Map<RouteAccess, List<RouteBase>> routesByAccess,
) {
  final result = <String, RouteAccess>{};
  void visit(List<RouteBase> routes, String parent, RouteAccess access) {
    for (final route in routes) {
      var fullPath = parent;
      if (route is GoRoute) {
        fullPath = route.path.startsWith('/')
            ? route.path
            : '${parent == '/' ? '' : parent}/${route.path}';
        if (result.containsKey(fullPath)) {
          throw StateError('URL の形 $fullPath が 2 か所で定義されています');
        }
        result[fullPath] = access;
      }
      visit(route.routes, fullPath, access);
    }
  }

  for (final MapEntry(key: access, value: routes) in routesByAccess.entries) {
    visit(routes, '', access);
  }
  return result;
}

/// 予約の流れで、どこまで選んだか。予約の流れの 2〜4 の画面を開けるかを決める。
enum ReserveProgress {
  /// まだ何も選んでいない。
  none,

  /// メニューを選んだ。
  menu,

  /// メニューと日時を選んだ。
  dateTime,
}

/// 予約の流れの画面を開くのに要る選択。
ReserveProgress _requiredProgress(String? fullPath) => switch (fullPath) {
  AppRoutes.reserveDatetime => ReserveProgress.menu,
  AppRoutes.reserveConfirm ||
  AppRoutes.reserveComplete => ReserveProgress.dateTime,
  _ => ReserveProgress.none,
};

/// 役割ごとの最初の画面（#33 要件 7）。
String initialLocationFor(UserRole role) => switch (role) {
  UserRole.customer => AppRoutes.home,
  UserRole.staff => AppRoutes.staffReservations,
};

/// 開ける人が [access] の画面（URL の形が [fullPath]）を開いたときの移り先。
/// そのまま開ける場合は `null`（要件 66・67・68、#33 要件 7）。
///
/// [access] が `null` なのは、一覧にない URL（経路に当たらない URL）である。
/// 予約の流れの 2〜4 の画面は、[reserveProgress] がそこまで進んでいなければ
/// （URL から直接開いたときや、再読み込みしたとき）メニュー選択に戻す。
String? redirectFor({
  required RouteAccess? access,
  required AppSession session,
  String? fullPath,
  ReserveProgress reserveProgress = ReserveProgress.none,
}) {
  switch (session) {
    case SessionLoading() || SessionFailed():
      // 役割が分かるまでは行き先を決めない（技術的な決定 28）。
      return null;
    case SignedOut():
      return access == RouteAccess.signedOut ? null : AppRoutes.login;
    case SignedIn(:final role):
      final allowed = switch (role) {
        UserRole.customer => RouteAccess.customer,
        UserRole.staff => RouteAccess.staff,
      };
      if (access != allowed) return initialLocationFor(role);
      return reserveProgress.index >= _requiredProgress(fullPath).index
          ? null
          : AppRoutes.reserve;
  }
}
