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

/// 役割ごとの最初の画面（#33 要件 7）。
String initialLocationFor(UserRole role) => switch (role) {
  UserRole.customer => AppRoutes.home,
  UserRole.staff => AppRoutes.staffReservations,
};

/// 開ける人が [access] の画面を開いたときの移り先。そのまま開ける場合は `null`
/// （要件 66・68、#33 要件 7）。
///
/// [access] が `null` なのは、一覧にない URL（経路に当たらない URL）である。
String? redirectFor({
  required RouteAccess? access,
  required AppSession session,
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
      return access == allowed ? null : initialLocationFor(role);
  }
}
