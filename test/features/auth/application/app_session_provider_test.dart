import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/routing/app_session.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/domain/user_role.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_member_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/recording_logger.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: false);
const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);
const _customerProfile = CustomerProfile(
  memberNumber: 1,
  fields: ProfileFields(lastName: '山田', firstName: '花子'),
);

({ProviderContainer container, List<AppSession> sessions}) _listen(
  FakeAuthRepository auth,
  FakeMemberRepository members, {
  FakeProfileRepository? profiles,
}) {
  final container = ProviderContainer.test(
    overrides: [
      ...fakeRepositoryOverrides(
        auth: auth,
        members: members,
        profiles: profiles,
      ),
      appLoggerProvider.overrideWithValue(RecordingLogger()),
    ],
  );
  final sessions = <AppSession>[];
  container.listen(
    appSessionProvider,
    (_, next) => sessions.add(next),
    fireImmediately: true,
  );
  return (container: container, sessions: sessions);
}

Future<void> _settle() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('ログインしていなければ、ログアウトの状態になる', () async {
    final (:container, sessions: _) = _listen(
      FakeAuthRepository(),
      FakeMemberRepository(),
    );
    await _settle();

    expect(container.read(appSessionProvider), isA<SignedOut>());
  });

  test('お客さんでログインしていれば、役割がお客さんになる', () async {
    final (:container, sessions: _) = _listen(
      FakeAuthRepository(signedInUser: _customer),
      FakeMemberRepository(),
    );
    await _settle();

    final session = container.read(appSessionProvider) as SignedIn;
    expect(session.user.uid, _customer.uid);
    expect(session.role, UserRole.customer);
  });

  test('メンバーのドキュメントがあれば、役割がスタッフになる', () async {
    final (:container, sessions: _) = _listen(
      FakeAuthRepository(signedInUser: _staff),
      FakeMemberRepository(),
    );
    await _settle();

    expect(
      (container.read(appSessionProvider) as SignedIn).role,
      UserRole.staff,
    );
  });

  test('起動時の確認が終わるまでは、読み込み中のままにする', () async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..gate = Completer<void>();
    final (:container, sessions: _) = _listen(auth, FakeMemberRepository());
    await _settle();

    expect(auth.calls, ['reload']);
    expect(container.read(appSessionProvider), isA<SessionLoading>());

    auth.gate!.complete();
    await _settle();
    expect(container.read(appSessionProvider), isA<SignedIn>());
  });

  test('役割の読み込みが終わるまでは、読み込み中のままにする', () async {
    final members = FakeMemberRepository()..holdRoles = true;
    final (:container, sessions: _) = _listen(
      FakeAuthRepository(signedInUser: _customer),
      members,
    );
    await _settle();

    expect(container.read(appSessionProvider), isA<SessionLoading>());

    members.releaseRoles();
    await _settle();
    expect(container.read(appSessionProvider), isA<SignedIn>());
  });

  test('起動時の確認でアカウントがなくなっていたら、ログアウトする', () async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..reloadError = const SessionExpiredException();
    final (:container, :sessions) = _listen(auth, FakeMemberRepository());
    await _settle();

    expect(auth.calls, ['reload', 'signOut']);
    expect(container.read(appSessionProvider), isA<SignedOut>());
    // 失効したアカウントのまま画面に進まない。
    expect(sessions, isNot(contains(isA<SignedIn>())));
  });

  test('起動時の確認が通信の失敗なら、ログインしたまま進む', () async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..reloadError = const AuthNetworkException();
    final (:container, sessions: _) = _listen(auth, FakeMemberRepository());
    await _settle();

    expect(auth.calls, ['reload']);
    expect(container.read(appSessionProvider), isA<SignedIn>());
  });

  test('保存済みのログイン状態があとから戻るとき（Web）も、起動時に確かめる', () async {
    final auth = FakeAuthRepository(signedInUser: _customer)
      ..restoring = Completer<void>()
      ..reloadError = const SessionExpiredException();
    final (:container, sessions: _) = _listen(auth, FakeMemberRepository());
    await _settle();
    expect(container.read(appSessionProvider), isA<SessionLoading>());

    auth.restoring!.complete();
    await _settle();

    expect(auth.calls, ['reload', 'signOut']);
    expect(container.read(appSessionProvider), isA<SignedOut>());
  });

  test('ログインしていなければ、起動時の確認をしない', () async {
    final auth = FakeAuthRepository();
    _listen(auth, FakeMemberRepository());
    await _settle();

    expect(auth.calls, isEmpty);
  });

  test('ログインの状態がなくなったら（認証の失効）、ログアウトの状態になる', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final (:container, sessions: _) = _listen(auth, FakeMemberRepository());
    await _settle();

    auth.emit(null);
    await _settle();

    expect(container.read(appSessionProvider), isA<SignedOut>());
  });

  test('役割の購読が認証の失効で失敗したら、ログアウトする', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final members = FakeMemberRepository();
    final (:container, :sessions) = _listen(auth, members);
    await _settle();

    members.emitError('c1', const SessionExpiredException());
    await _settle();

    expect(auth.calls.last, 'signOut');
    expect(container.read(appSessionProvider), isA<SignedOut>());
    expect(sessions, isNot(contains(isA<SessionFailed>())));
  });

  test('ログアウトした後に、前のアカウントの役割が読めなくなっても、何もしない', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final members = FakeMemberRepository();
    final (:container, sessions: _) = _listen(auth, members);
    await _settle();

    await auth.signOut();
    // Firestore は、ログアウトの後に購読を permission-denied で終える。
    members.emitError('c1', const SessionExpiredException());
    await _settle();

    expect(auth.calls.where((call) => call == 'signOut'), hasLength(1));
    expect(container.read(appSessionProvider), isA<SignedOut>());
  });

  test('ログインし直した後に、前のアカウントの役割が読めなくなっても、新しいアカウントはログアウトしない', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final members = FakeMemberRepository();
    final (:container, sessions: _) = _listen(auth, members);
    await _settle();

    auth.emit(_staff);
    members.emitError('c1', const SessionExpiredException());
    await _settle();

    expect(auth.calls, isNot(contains('signOut')));
    expect(
      (container.read(appSessionProvider) as SignedIn).role,
      UserRole.staff,
    );
  });

  test('役割の購読が通信の失敗なら、読み込みの失敗になる', () async {
    final members = FakeMemberRepository();
    final (:container, sessions: _) = _listen(
      FakeAuthRepository(signedInUser: _customer),
      members,
    );
    await _settle();

    members.emitError('c1', const AuthNetworkException());
    await _settle();

    expect(container.read(appSessionProvider), isA<SessionFailed>());
  });

  test('同じアカウントが流れ直しても（トークンの更新など）、状態の変化を伝えない', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    // プロフィールがあるので、作らない（表示名も書かない）。
    final (:container, :sessions) = _listen(
      auth,
      FakeMemberRepository(),
      profiles: FakeProfileRepository(profiles: {'c1': _customerProfile}),
    );
    await _settle();
    final count = sessions.length;

    auth.emit(_customer);
    await _settle();

    expect(sessions, hasLength(count));
  });

  test('同じ役割が流れ直しても、状態の変化を伝えない', () async {
    final members = FakeMemberRepository();
    final (:container, :sessions) = _listen(
      FakeAuthRepository(signedInUser: _customer),
      members,
    );
    await _settle();
    final count = sessions.length;

    members.releaseRoles();
    await _settle();

    expect(sessions, hasLength(count));
  });

  test('表示名が変わったときは、状態の変化を伝える', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final (:container, :sessions) = _listen(auth, FakeMemberRepository());
    await _settle();

    auth.emit(_customer.copyWith(displayName: 'ゲスト-A1B2'));
    await _settle();

    expect((sessions.last as SignedIn).user.displayName, 'ゲスト-A1B2');
  });

  test('ログインし直すと、新しいアカウントの役割を読む', () async {
    final auth = FakeAuthRepository(signedInUser: _customer);
    final members = FakeMemberRepository();
    final (:container, sessions: _) = _listen(auth, members);
    await _settle();

    auth.emit(_staff);
    await _settle();

    expect(
      (container.read(appSessionProvider) as SignedIn).role,
      UserRole.staff,
    );
    expect(members.watchedUids, ['c1', 'demo-staff']);
  });
}
