import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

/// 画面を開ける人。
enum _Access { signedOut, customer, staff }

const _accessByPath = <String, _Access>{
  AppRoutes.login: _Access.signedOut,
  AppRoutes.signup: _Access.signedOut,
  AppRoutes.home: _Access.customer,
  AppRoutes.reserve: _Access.customer,
  AppRoutes.reserveDatetime: _Access.customer,
  AppRoutes.reserveConfirm: _Access.customer,
  AppRoutes.reserveComplete: _Access.customer,
  AppRoutes.reservations: _Access.customer,
  AppRoutes.staffReservations: _Access.staff,
  AppRoutes.staffSettings: _Access.staff,
  AppRoutes.staffHours: _Access.staff,
  AppRoutes.staffClosedDays: _Access.staff,
  AppRoutes.staffMenus: _Access.staff,
  AppRoutes.staffMenuNew: _Access.staff,
};

/// `/staff/settings/menus/:menuId`
final _staffMenuEditPattern = RegExp(r'^/staff/settings/menus/[^/]+$');

_Access? _accessOf(String path, {required bool signupEnabled}) {
  if (path == AppRoutes.signup && !signupEnabled) return null;
  return _accessByPath[path] ??
      (_staffMenuEditPattern.hasMatch(path) ? _Access.staff : null);
}

/// 役割ごとの最初の画面（#33 要件 7）。
String initialLocationFor(UserRole role) => switch (role) {
  UserRole.customer => AppRoutes.home,
  UserRole.staff => AppRoutes.staffReservations,
};

/// [path] を開いたときの移り先。そのまま開ける場合は `null`（要件 66・68、#33 要件 7）。
///
/// [signupEnabled] が `false` のビルド（公開デモ）では、`/signup` を一覧にない URL として扱う。
String? redirectFor({
  required String path,
  required AppSession session,
  required bool signupEnabled,
}) {
  final access = _accessOf(path, signupEnabled: signupEnabled);
  switch (session) {
    case SessionLoading() || SessionFailed():
      // 役割が分かるまでは行き先を決めない（技術的な決定 28）。
      return null;
    case SignedOut():
      return access == _Access.signedOut ? null : AppRoutes.login;
    case SignedIn(:final role):
      final allowed = switch (role) {
        UserRole.customer => _Access.customer,
        UserRole.staff => _Access.staff,
      };
      return access == allowed ? null : initialLocationFor(role);
  }
}
