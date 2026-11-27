// アカウント登録の入力の受け渡し（#134 要件 27・29、技術的な決定 6）。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/signup_profile_input.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/recording_logger.dart';

const _a = AuthUser(uid: 'a', isAnonymous: false);
const _b = AuthUser(uid: 'b', isAnonymous: false);
const _fields = ProfileFields(lastName: '山田', firstName: '花子');

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// [auth] でログイン状態を流す、入力の受け渡しの入れ物。
Future<SignupProfileInput> _input(
  FakeAuthRepository auth, {
  FakeProfileRepository? profiles,
}) async {
  final container = ProviderContainer.test(
    overrides: [
      ...fakeRepositoryOverrides(auth: auth, profiles: profiles),
      appLoggerProvider.overrideWithValue(RecordingLogger()),
    ],
  );
  // アプリと同じく、行き先の振り分けを動かしておく（ログイン状態の購読は、これが
  // listen している間だけ動く）。
  final input = (container..listen(appSessionProvider, (_, _) {})).read(
    signupProfileInputProvider.notifier,
  );
  await _settle();
  return input;
}

void main() {
  test('覚えた uid と同じアカウントにだけ、入力を渡す', () async {
    final input = await _input(FakeAuthRepository(signedInUser: _a));

    input.remember(uid: 'a', fields: _fields);

    expect(input.fieldsFor('a'), _fields);
    expect(input.fieldsFor('b'), isNull);
  });

  test(
    'ログインしていない状態からアカウントを作った直後（ログインしていない → A）は、捨てずに A のプロフィールを作るのに使う',
    () async {
      final auth = FakeAuthRepository();
      final profiles = FakeProfileRepository();
      final input = await _input(auth, profiles: profiles);

      input.remember(uid: 'a', fields: _fields);
      auth.emit(_a);
      await _settle();

      expect(profiles.createCalls.single.fields, _fields);
      // 作り終わったので捨てる。
      expect(input.fieldsFor('a'), isNull);
    },
  );

  test('A でログインしたまま、別のアカウント B に切り替わったら捨てる', () async {
    final auth = FakeAuthRepository(signedInUser: _a);
    final input = await _input(auth);
    input.remember(uid: 'a', fields: _fields);

    auth.emit(_b);
    await _settle();

    expect(input.fieldsFor('a'), isNull);
  });

  test('A からログアウトしたら捨てる', () async {
    final auth = FakeAuthRepository(signedInUser: _a);
    final input = await _input(auth);
    input.remember(uid: 'a', fields: _fields);

    auth.emit(null);
    await _settle();

    expect(input.fieldsFor('a'), isNull);
  });

  test('作り終わったら、その uid の入力だけを捨てる', () async {
    final input = await _input(FakeAuthRepository(signedInUser: _a));
    input
      ..remember(uid: 'a', fields: _fields)
      ..discard('b');
    expect(input.fieldsFor('a'), _fields);

    input.discard('a');
    expect(input.fieldsFor('a'), isNull);
  });

  test('登録が失敗したとき（discardAll）は、uid によらず捨てる', () async {
    final input = await _input(FakeAuthRepository(signedInUser: _a));
    input
      ..remember(uid: 'a', fields: _fields)
      ..discardAll();

    expect(input.fieldsFor('a'), isNull);
  });
}
