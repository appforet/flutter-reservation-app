import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';

void main() {
  const user = AuthUser(uid: 'c1', isAnonymous: false);

  test('アカウントと役割が同じ SignedIn は等しい', () {
    // const で同じものにならないよう、実行時に作る。
    final a = SignedIn(user: user.copyWith(), role: UserRole.customer);
    final b = SignedIn(user: user.copyWith(), role: UserRole.customer);

    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('役割やアカウントが違えば等しくない', () {
    const a = SignedIn(user: user, role: UserRole.customer);

    expect(a, isNot(const SignedIn(user: user, role: UserRole.staff)));
    expect(
      a,
      isNot(
        SignedIn(
          user: user.copyWith(uid: 'c2'),
          role: UserRole.customer,
        ),
      ),
    );
  });

  test('同じ失敗の SessionFailed は等しい', () {
    final error = Exception('offline');

    expect(SessionFailed(error), SessionFailed(error));
    expect(SessionFailed(error).hashCode, SessionFailed(error).hashCode);
  });
}
