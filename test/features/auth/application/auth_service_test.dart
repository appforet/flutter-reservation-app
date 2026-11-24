import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';

void main() {
  test('認証の失効のあとのログアウトで、認証のリポジトリからログアウトする', () async {
    final auth = FakeAuthRepository(
      signedInUser: const AuthUser(uid: 'c1', isAnonymous: false),
    );
    final container = ProviderContainer.test(
      overrides: fakeRepositoryOverrides(auth: auth),
    );

    await container.read(authServiceProvider).signOutAfterSessionExpired();

    expect(auth.calls, ['signOut']);
    expect(auth.currentUser, isNull);
  });
}
