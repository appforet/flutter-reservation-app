/// 画面の URL（要件 66、#33 要件 8）。
abstract final class AppRoutes {
  static const login = '/login';
  static const signup = '/signup';

  static const home = '/home';
  static const reserve = '/reserve';

  /// [menuId] のメニューを選んで予約の流れに入る URL（`/reserve?menuId=<ID>`、
  /// 要件 66。ホームのメニューのカードから）。
  static String reserveWithMenu(String menuId) => Uri(
    path: reserve,
    queryParameters: {reserveMenuIdParameter: menuId},
  ).toString();

  /// [reserveWithMenu] の問い合わせの引数の名前。
  static const reserveMenuIdParameter = 'menuId';
  static const reserveDatetime = '/reserve/datetime';
  static const reserveConfirm = '/reserve/confirm';
  static const reserveComplete = '/reserve/complete';
  static const reservations = '/reservations';

  static const staffReservations = '/staff/reservations';
  static const staffSettings = '/staff/settings';
  static const staffHours = '/staff/settings/hours';
  static const staffClosedDays = '/staff/settings/closed-days';

  /// メニュー管理（技術的な決定 5）。
  static const staffMenus = '/staff/menus';
  static const staffMenuNew = '/staff/menus/new';
  static String staffMenuEdit(String menuId) => '$staffMenus/$menuId';
}
