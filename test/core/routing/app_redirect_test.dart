import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:reservation_app/core/routing/app_redirect.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

const _customer = SignedIn(
  user: AuthUser(uid: 'c1', isAnonymous: false),
  role: UserRole.customer,
);
const _staff = SignedIn(
  user: AuthUser(uid: 's1', isAnonymous: false),
  role: UserRole.staff,
);

GoRoute _route(String path, {List<RouteBase> routes = const []}) => GoRoute(
  path: path,
  builder: (context, state) => const SizedBox(),
  routes: routes,
);

ShellRoute _shell(List<RouteBase> routes) => ShellRoute(
  builder: (context, state, child) => child,
  routes: routes,
);

void main() {
  group('routeAccessOf', () {
    test('経路の木から、URL の形ごとの開ける人を求める（シェルの中と子の経路を含む）', () {
      final access = routeAccessOf({
        RouteAccess.signedOut: [_route('/login')],
        RouteAccess.customer: [
          _shell([
            _route('/reserve', routes: [_route('datetime')]),
          ]),
        ],
        RouteAccess.staff: [
          _shell([
            _route(
              '/staff/settings',
              routes: [
                _route('menus', routes: [_route(':menuId')]),
              ],
            ),
          ]),
        ],
      });

      expect(access, {
        '/login': RouteAccess.signedOut,
        '/reserve': RouteAccess.customer,
        '/reserve/datetime': RouteAccess.customer,
        '/staff/settings': RouteAccess.staff,
        '/staff/settings/menus': RouteAccess.staff,
        '/staff/settings/menus/:menuId': RouteAccess.staff,
      });
    });

    test('同じ形の URL を 2 つの開ける人に入れると、エラーにする', () {
      expect(
        () => routeAccessOf({
          RouteAccess.customer: [_route('/home')],
          RouteAccess.staff: [_route('/home')],
        }),
        throwsStateError,
      );
    });
  });

  group('legacyRedirectFor', () {
    test('古い設定・営業時間・休業日の URL は /staff/schedule に置き換える（#87 の技術的な決定 5）', () {
      for (final path in [
        '/staff/settings',
        '/staff/settings/hours',
        '/staff/settings/closed-days',
      ]) {
        expect(legacyRedirectFor(Uri.parse(path)), '/staff/schedule');
      }
    });

    test('古いメニューの URL は、/staff/menus の下の URL に置き換える（#99）', () {
      expect(
        legacyRedirectFor(Uri.parse('/staff/settings/menus')),
        '/staff/menus',
      );
      expect(
        legacyRedirectFor(Uri.parse('/staff/settings/menus/new')),
        '/staff/menus/new',
      );
      expect(
        legacyRedirectFor(Uri.parse('/staff/settings/menus/zenshin-60')),
        '/staff/menus/zenshin-60',
      );
    });

    test('/reservations は /mypage に置き換える（#87 の技術的な決定 5）', () {
      expect(legacyRedirectFor(Uri.parse('/reservations')), '/mypage');
    });

    test('問い合わせの引数は残す', () {
      expect(
        legacyRedirectFor(Uri.parse('/staff/settings/hours?from=x')),
        '/staff/schedule?from=x',
      );
      expect(
        legacyRedirectFor(Uri.parse('/staff/settings/menus/zenshin-60?from=x')),
        '/staff/menus/zenshin-60?from=x',
      );
    });

    test('古い URL でなければ置き換えない', () {
      for (final path in [
        '/staff/schedule',
        '/staff/home',
        '/staff/settings/hours/extra',
        '/staff/menus',
        '/staff/menus/new',
        '/staff/menus/zenshin-60',
        '/staff/settings/menus/m1/extra',
        '/staff/settings/menusx',
        '/mypage',
        '/reservations/r1',
        '/home',
        '/welcome',
        '/welcome/shop',
        '/login',
      ]) {
        expect(legacyRedirectFor(Uri.parse(path)), isNull, reason: path);
      }
    });
  });

  group('redirectFor', () {
    test('役割の読み込みが終わるまでは、どの URL でも行き先を決めない', () {
      for (final access in [null, ...RouteAccess.values]) {
        expect(
          redirectFor(access: access, session: const SessionLoading()),
          isNull,
        );
      }
    });

    test(
      'ログインしていない人の移り先は、signedOutLocation で替えられる（D-11 のあとはログイン画面、#87 要件 36）',
      () {
        expect(
          redirectFor(
            access: RouteAccess.customer,
            session: const SignedOut(),
            signedOutLocation: '/login',
          ),
          '/login',
        );
        expect(
          redirectFor(
            access: RouteAccess.signedOut,
            session: const SignedOut(),
            signedOutLocation: '/login',
          ),
          isNull,
        );
      },
    );

    test('役割の読み込みに失敗したときも、行き先を決めない', () {
      expect(
        redirectFor(
          access: RouteAccess.customer,
          session: SessionFailed(Exception('x')),
        ),
        isNull,
      );
    });

    test('ログインしていない人は、ログインしていない人の画面だけを開け、それ以外は /welcome に移る（#87 要件 15）', () {
      const session = SignedOut();
      expect(
        redirectFor(access: RouteAccess.signedOut, session: session),
        isNull,
      );
      for (final access in [null, RouteAccess.customer, RouteAccess.staff]) {
        expect(redirectFor(access: access, session: session), '/welcome');
      }
    });

    test('お客さんは、お客さんの画面だけを開け、それ以外は /home に移る', () {
      expect(
        redirectFor(access: RouteAccess.customer, session: _customer),
        isNull,
      );
      for (final access in [null, RouteAccess.signedOut, RouteAccess.staff]) {
        expect(redirectFor(access: access, session: _customer), '/home');
      }
    });

    test('スタッフは、スタッフの画面だけを開け、それ以外は管理者のホーム（/staff/home）に移る', () {
      expect(redirectFor(access: RouteAccess.staff, session: _staff), isNull);
      for (final access in [
        null,
        RouteAccess.signedOut,
        RouteAccess.customer,
      ]) {
        expect(
          redirectFor(access: access, session: _staff),
          '/staff/home',
        );
      }
    });

    test('予約の流れの 2〜4 は、そこまでの選択がなければ /reserve に移る（要件 67）', () {
      String? redirect(String fullPath, ReserveProgress progress) =>
          redirectFor(
            access: RouteAccess.customer,
            session: _customer,
            fullPath: fullPath,
            reserveProgress: progress,
          );

      expect(redirect('/reserve', ReserveProgress.none), isNull);
      expect(redirect('/reserve', ReserveProgress.completed), isNull);
      expect(redirect('/reserve/datetime', ReserveProgress.none), '/reserve');
      expect(redirect('/reserve/datetime', ReserveProgress.menu), isNull);
      expect(redirect('/reserve/datetime', ReserveProgress.dateTime), isNull);
      expect(redirect('/reserve/confirm', ReserveProgress.none), '/reserve');
      expect(redirect('/reserve/confirm', ReserveProgress.menu), '/reserve');
      expect(redirect('/reserve/confirm', ReserveProgress.dateTime), isNull);
      expect(redirect('/reserve/complete', ReserveProgress.none), '/reserve');
      expect(redirect('/reserve/complete', ReserveProgress.menu), '/reserve');
      expect(
        redirect('/reserve/complete', ReserveProgress.dateTime),
        '/reserve',
      );
      expect(redirect('/reserve/complete', ReserveProgress.completed), isNull);
    });

    test('予約が完了したあとは、日時選択と内容の確認を開けない（要件 28）', () {
      for (final path in ['/reserve/datetime', '/reserve/confirm']) {
        expect(
          redirectFor(
            access: RouteAccess.customer,
            session: _customer,
            fullPath: path,
            reserveProgress: ReserveProgress.completed,
          ),
          '/reserve',
        );
      }
    });

    test('役割の振り分けが先で、スタッフが予約の流れを開くとスタッフの最初の画面に移る', () {
      expect(
        redirectFor(
          access: RouteAccess.customer,
          session: _staff,
          fullPath: '/reserve/datetime',
          reserveProgress: ReserveProgress.dateTime,
        ),
        '/staff/home',
      );
    });
  });

  group('redirectForTop', () {
    String? redirect(String? topFullPath, ReserveProgress progress) =>
        redirectForTop(topFullPath: topFullPath, reserveProgress: progress);

    test('完了のあとは、積んだ日時選択と内容の確認を、メニュー選択に移す', () {
      expect(
        redirect('/reserve/confirm', ReserveProgress.completed),
        '/reserve',
      );
      expect(
        redirect('/reserve/datetime', ReserveProgress.completed),
        '/reserve',
      );
      expect(redirect('/reserve/complete', ReserveProgress.completed), isNull);
    });

    test('選んだものが足りない画面は、メニュー選択に移す', () {
      expect(redirect('/reserve/datetime', ReserveProgress.none), '/reserve');
      expect(redirect('/reserve/confirm', ReserveProgress.menu), '/reserve');
    });

    test('進み具合に合う画面と、予約の流れのほかの画面は、そのまま', () {
      expect(redirect('/reserve/datetime', ReserveProgress.menu), isNull);
      expect(redirect('/reserve/datetime', ReserveProgress.dateTime), isNull);
      expect(redirect('/reserve/confirm', ReserveProgress.dateTime), isNull);
      for (final progress in ReserveProgress.values) {
        expect(redirect('/reserve', progress), isNull);
        expect(redirect('/home', progress), isNull);
        expect(redirect(null, progress), isNull);
      }
    });
  });
}
