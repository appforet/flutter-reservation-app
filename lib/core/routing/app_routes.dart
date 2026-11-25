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

  /// マイページ（技術的な決定 5）。
  static const mypage = '/mypage';

  /// [reservationId] の予約詳細（`/mypage/reservations/:reservationId`）。
  static String reservationDetail(String reservationId) =>
      '$mypage/reservations/$reservationId';

  /// 予約詳細の URL の形（経路の定義と、[reservationDetail] の引数の名前）。
  static const reservationDetailPath = 'reservations/:reservationId';
  static const reservationIdParameter = 'reservationId';

  static const staffReservations = '/staff/reservations';
  static const staffSettings = '/staff/settings';
  static const staffHours = '/staff/settings/hours';
  static const staffClosedDays = '/staff/settings/closed-days';
  static const staffMenus = '/staff/settings/menus';
  static const staffMenuNew = '/staff/settings/menus/new';
  static String staffMenuEdit(String menuId) => '$staffMenus/$menuId';
}
