import 'package:flutter_test/flutter_test.dart';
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

const _customerPaths = [
  '/home',
  '/reserve',
  '/reserve/datetime',
  '/reserve/confirm',
  '/reserve/complete',
  '/reservations',
];
const _staffPaths = [
  '/staff/reservations',
  '/staff/settings',
  '/staff/settings/hours',
  '/staff/settings/closed-days',
  '/staff/settings/menus',
  '/staff/settings/menus/new',
  '/staff/settings/menus/menu-1',
];
const _unknownPaths = [
  '/',
  '/nowhere',
  '/home/extra',
  '/staff',
  '/staff/settings/menus/menu-1/extra',
];

String? _redirect(
  String path,
  AppSession session, {
  bool signupEnabled = true,
}) => redirectFor(
  path: path,
  session: session,
  signupEnabled: signupEnabled,
);

void main() {
  group('役割の読み込みが終わるまでは', () {
    for (final path in ['/login', '/home', '/staff/settings', '/nowhere']) {
      test('$path を開いても行き先を決めない', () {
        expect(_redirect(path, const SessionLoading()), isNull);
      });
    }
  });

  group('ログインしていない人は', () {
    test('/login を開ける', () {
      expect(_redirect('/login', const SignedOut()), isNull);
    });

    test('新規登録の入口があるときは /signup を開ける', () {
      expect(_redirect('/signup', const SignedOut()), isNull);
    });

    test('新規登録の入口がないビルドでは、/signup を開くと /login に移る', () {
      expect(
        _redirect('/signup', const SignedOut(), signupEnabled: false),
        '/login',
      );
    });

    for (final path in [..._customerPaths, ..._staffPaths, ..._unknownPaths]) {
      test('$path を開くと /login に移る', () {
        expect(_redirect(path, const SignedOut()), '/login');
      });
    }
  });

  group('お客さんは', () {
    for (final path in _customerPaths) {
      test('$path を開ける', () {
        expect(_redirect(path, _customer), isNull);
      });
    }

    for (final path in [
      '/login',
      '/signup',
      ..._staffPaths,
      ..._unknownPaths,
    ]) {
      test('$path を開くと /home に移る', () {
        expect(_redirect(path, _customer), '/home');
      });
    }
  });

  group('スタッフは', () {
    for (final path in _staffPaths) {
      test('$path を開ける', () {
        expect(_redirect(path, _staff), isNull);
      });
    }

    for (final path in [
      '/login',
      '/signup',
      ..._customerPaths,
      ..._unknownPaths,
    ]) {
      test('$path を開くと /staff/reservations に移る', () {
        expect(_redirect(path, _staff), '/staff/reservations');
      });
    }
  });

  test('役割の読み込みに失敗したときも、行き先を決めない', () {
    expect(_redirect('/home', SessionFailed(Exception('x'))), isNull);
  });
}
