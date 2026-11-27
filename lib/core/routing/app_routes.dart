/// 画面の URL（要件 66、#33 要件 8）。
abstract final class AppRoutes {
  /// ようこそ（ログインしていない人の最初の画面。#87 の技術的な決定 5）。
  static const welcome = '/welcome';

  /// ログインしていない人のお店（ようこその下。#87 の技術的な決定 5）。
  static const welcomeShop = '/welcome/shop';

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

  /// プロフィール編集（マイページの下。#134 要件 36）。
  static const mypageProfile = '/mypage/profile';

  /// [reservationId] の予約詳細（`/mypage/reservations/:reservationId`）。
  static String reservationDetail(String reservationId) =>
      '$mypage/reservations/$reservationId';

  /// 予約詳細の URL の形（経路の定義と、[reservationDetail] の引数の名前）。
  static const reservationDetailPath = 'reservations/:reservationId';
  static const reservationIdParameter = 'reservationId';

  /// お店（お客さんのタブ。#87 の技術的な決定 5）。
  static const shop = '/shop';

  /// 管理者のホーム（スタッフの最初の画面。#87 の技術的な決定 5）。
  static const staffHome = '/staff/home';

  static const staffReservations = '/staff/reservations';

  /// 営業時間・予約枠（#87 の技術的な決定 5）。
  static const staffSchedule = '/staff/schedule';

  /// メニュー管理（#87 の技術的な決定 5、#99）。
  static const staffMenus = '/staff/menus';
  static const staffMenuNew = '/staff/menus/new';
  static String staffMenuEdit(String menuId) => '$staffMenus/$menuId';
}
