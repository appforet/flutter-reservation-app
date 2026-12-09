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
/// `/staff/menus/:menuId`）ごとの開ける人を求める。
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

/// 古い URL と、置き換える新しい URL（#87 の技術的な決定 5 の表）。
///
/// 画面を作り直す作業項目が、古い URL をなくすときに、ここに足す。
const Map<String, String> _legacyLocations = {
  '/reservations': AppRoutes.mypage,
  '/staff/settings': AppRoutes.staffSchedule,
  '/staff/settings/hours': AppRoutes.staffSchedule,
  '/staff/settings/closed-days': AppRoutes.staffSchedule,
  '/staff/settings/menus': AppRoutes.staffMenus,
  '/staff/settings/menus/new': AppRoutes.staffMenuNew,
};

/// 古いメニューの編集の URL（`/staff/settings/menus/:menuId`、#99）の、`:menuId` の前まで。
const _legacyMenuEditPrefix = '/staff/settings/menus/';

/// [uri] が古い URL なら、置き換える新しい URL（問い合わせの引数は残す）。
/// 古い URL でなければ `null`。
///
/// 役割での振り分け（[redirectFor]）より前に行う。置き換えたあとの URL で、
/// もう一度振り分けが行われる（ログインしていない人はようこそに移る）。
String? legacyRedirectFor(Uri uri) {
  final location = _legacyLocationOf(uri.path);
  if (location == null) return null;
  return uri.replace(path: location).toString();
}

/// 古い URL の道筋 [path] を置き換える、新しい URL の道筋。古い URL でなければ `null`。
String? _legacyLocationOf(String path) {
  final location = _legacyLocations[path];
  if (location != null) return location;
  if (path.startsWith(_legacyMenuEditPrefix)) {
    final menuId = path.substring(_legacyMenuEditPrefix.length);
    if (menuId.isNotEmpty && !menuId.contains('/')) {
      return AppRoutes.staffMenuEdit(menuId);
    }
  }
  return null;
}

/// 予約の流れで、どこまで進んだか。予約の流れの 2〜4 の画面を開けるかを決める。
enum ReserveProgress {
  /// まだ何も選んでいない。
  none,

  /// メニューを選んだ。
  menu,

  /// メニューと日時を選んだ。
  dateTime,

  /// 予約が完了した。完了画面だけを開ける。内容の確認に戻って
  /// もう一度確定することはできない（要件 28）。
  completed,
}

/// 予約の流れの画面を、[progress] のときに開けるか。
bool _canOpen(String? fullPath, ReserveProgress progress) => switch (fullPath) {
  AppRoutes.reserveDatetime =>
    progress == ReserveProgress.menu || progress == ReserveProgress.dateTime,
  AppRoutes.reserveConfirm => progress == ReserveProgress.dateTime,
  AppRoutes.reserveComplete => progress == ReserveProgress.completed,
  _ => true,
};

/// 画面の重なりのいちばん上が、URL の形が [topFullPath] の画面のときの移り先。
/// そのままでよい場合は `null`（#233）。
///
/// 予約の流れの日時選択と内容の確認は、メニュー選択の上に積んで開く（`push`）ので、
/// URL はメニュー選択のままになる。ブラウザの「戻る」「進む」は、履歴に残した重なりを
/// そのまま戻し、URL しか [redirectFor] を通さないので、積んだ画面は、重なりが
/// 変わるたびに、ここで確かめる。決まりは [redirectFor] と同じ（[_canOpen]）。
String? redirectForTop({
  required String? topFullPath,
  required ReserveProgress reserveProgress,
}) => _canOpen(topFullPath, reserveProgress) ? null : AppRoutes.reserve;

/// 役割ごとの最初の画面（#33 要件 7。スタッフは管理者のホーム、#87 要件 13）。
String initialLocationFor(UserRole role) => switch (role) {
  UserRole.customer => AppRoutes.home,
  UserRole.staff => AppRoutes.staffHome,
};

/// 開ける人が [access] の画面（URL の形が [fullPath]）を開いたときの移り先。
/// そのまま開ける場合は `null`（要件 66・67・68、#33 要件 7）。
///
/// [access] が `null` なのは、一覧にない URL（経路に当たらない URL）である。
/// 予約の流れの 2〜4 の画面は、[reserveProgress] がそこまで進んでいなければ
/// （URL から直接開いたときや、再読み込みしたとき）メニュー選択に戻す。予約が
/// 完了したあとは、完了画面のほかはメニュー選択に戻す。
///
/// ログインしていない人が、ログインしていない人の画面のほかを開いたときは、
/// [signedOutLocation]（ふつうはようこそ。`SignedOutLanding`）に移す。
String? redirectFor({
  required RouteAccess? access,
  required AppSession session,
  String? fullPath,
  ReserveProgress reserveProgress = ReserveProgress.none,
  String signedOutLocation = AppRoutes.welcome,
}) {
  switch (session) {
    case SessionLoading() || SessionFailed():
      // 役割が分かるまでは行き先を決めない（技術的な決定 28）。
      return null;
    case SignedOut():
      // ログインしていない人の画面のほかは、ようこそ（D-11 のあとはログイン画面）に
      // 移す（#87 要件 15・36）。
      return access == RouteAccess.signedOut ? null : signedOutLocation;
    case SignedIn(:final role):
      final allowed = switch (role) {
        UserRole.customer => RouteAccess.customer,
        UserRole.staff => RouteAccess.staff,
      };
      if (access != allowed) return initialLocationFor(role);
      return _canOpen(fullPath, reserveProgress) ? null : AppRoutes.reserve;
  }
}
