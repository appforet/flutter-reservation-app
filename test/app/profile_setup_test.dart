// ログインのあとの、お客さんのプロフィールの確かめと作成（#134 要件 10・27〜31、
// テスト方針 5）。偽物のリポジトリで、アプリ全体を動かして確かめる。
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/app.dart';
import 'package:reservation_app/core/routing/app_routes.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/auth/presentation/login_page.dart';
import 'package:reservation_app/features/home/presentation/home_page.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/reservation/presentation/my_page.dart';

import '../support/app_harness.dart';
import '../support/fake_auth_repository.dart';
import '../support/fake_profile_repository.dart';
import '../support/sequence_random.dart';

const _customer = AuthUser(uid: 'c1', isAnonymous: false, displayName: '山田');
const _staff = AuthUser(uid: 'demo-staff', isAnonymous: false);

/// 「ゲスト-A1B2」を作る乱数（英大文字 26 字と数字 10 字の順に並べた 36 字から選ぶ）。
SequenceRandom _a1b2() => SequenceRandom([0, 27, 1, 28]);

String _homeName(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(HomeKeys.customerName)).data!;

String _myPageName(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(MyPageKeys.name)).data!;

/// 進行表示が回り続けるので、pumpAndSettle の代わりに少しずつ時間を進める。
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('お試しのお客さん（#134 要件 10）', () {
    testWidgets(
      '「お客さんとして試す」で入ると、ゲスト A1B2 のプロフィールと会員番号ができ、ホームとマイページに出る',
      (
        tester,
      ) async {
        final app = await AppHarness.pump(tester, random: _a1b2());
        await app.openLogin();

        await app.tap(LoginPage.tryAsCustomerKey);

        final uid = app.auth.currentUser!.uid;
        expect(
          app.profiles.profileOf(uid),
          const CustomerProfile(
            memberNumber: 1,
            fields: ProfileFields(lastName: 'ゲスト', firstName: 'A1B2'),
          ),
        );
        expect(app.location, AppRoutes.home);
        expect(_homeName(tester), 'ゲスト　A1B2 さん');
        await app.open(AppRoutes.mypage);
        expect(_myPageName(tester), 'ゲスト　A1B2 様');
      },
    );

    testWidgets('表示名の保存が終わるまで作らずに待ち、保存した表示名から作る', (tester) async {
      final app = await AppHarness.pump(tester, random: _a1b2());
      await app.openLogin();
      // 本物と同じく、表示名のないログイン状態が先に流れる。
      app.auth.displayNameGate = Completer<void>();

      await tester.tap(find.byKey(LoginPage.tryAsCustomerKey));
      await _pumpFrames(tester);

      expect(app.auth.currentUser!.displayName, isNull);
      expect(app.profiles.createCalls, isEmpty);
      expect(find.byKey(SessionGateKeys.loading), findsOneWidget);

      app.auth.displayNameGate!.complete();
      await tester.pumpAndSettle();

      expect(app.profiles.createCalls.single.fields.fullName, 'ゲスト　A1B2');
      expect(app.location, AppRoutes.home);
    });

    testWidgets('作ったあとに、表示名を「姓 名」に書き直す（#134 要件 6）', (tester) async {
      final app = await AppHarness.pump(tester, random: _a1b2());
      await app.openLogin();

      await app.tap(LoginPage.tryAsCustomerKey);

      expect(app.auth.updatedDisplayNames, ['ゲスト　A1B2']);
    });
  });

  group('入力が手元にないとき（#134 要件 27）', () {
    testWidgets('この Spec より前に作ったアカウントは、表示名から姓を作り（21 文字以上は 20 文字で切る）、名は空で作る', (
      tester,
    ) async {
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(
          signedInUser: AuthUser(
            uid: 'c1',
            isAnonymous: false,
            displayName: '${'あ' * 20}い',
          ),
        ),
      );

      expect(
        app.profiles.profileOf('c1')!.fields,
        ProfileFields(lastName: 'あ' * 20),
      );
      expect(_homeName(tester), '${'あ' * 20} さん');
    });

    testWidgets('すでにプロフィールがあれば、書かずに進む（表示名も書かない）', (tester) async {
      const profile = CustomerProfile(
        memberNumber: 7,
        fields: ProfileFields(lastName: '山田', firstName: '花子'),
      );
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        profiles: FakeProfileRepository(profiles: {'c1': profile}),
      );

      expect(app.profiles.created, isEmpty);
      expect(app.profiles.profileOf('c1'), profile);
      expect(app.auth.updatedDisplayNames, isEmpty);
      expect(app.location, AppRoutes.home);
      expect(_homeName(tester), '山田　花子 さん');
    });
  });

  testWidgets('スタッフでログインしても、プロフィールを作らない（#134 要件 30）', (tester) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _staff),
    );

    expect(app.location, AppRoutes.staffHome);
    expect(app.profiles.createCalls, isEmpty);
  });

  group('確かめと作成の間（#134 要件 28）', () {
    testWidgets('作り終わるまで進行表示を出し、お客さんの画面に進まない', (tester) async {
      final profiles = FakeProfileRepository()..createGate = Completer<void>();
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        profiles: profiles,
        settle: false,
      );
      await _pumpFrames(tester);

      expect(profiles.createCalls, hasLength(1));
      expect(find.byKey(SessionGateKeys.loading), findsOneWidget);
      expect(find.byKey(HomeKeys.customerName), findsNothing);

      profiles.createGate!.complete();
      await tester.pumpAndSettle();

      expect(find.byKey(SessionGateKeys.loading), findsNothing);
      expect(app.location, AppRoutes.home);
    });

    testWidgets('作成の途中で表示名が変わってセッションの流れが組み直されても、作成は 1 回だけで、失敗にならない', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()..createGate = Completer<void>();
      final auth = FakeAuthRepository(signedInUser: _customer);
      final app = await AppHarness.pump(
        tester,
        auth: auth,
        profiles: profiles,
        settle: false,
      );
      await _pumpFrames(tester);
      expect(profiles.createCalls, hasLength(1));

      // ほかの端末で表示名を変えた、など（userChanges が流れ直す）。
      auth.emit(_customer.copyWith(displayName: '山田 太郎'));
      await _pumpFrames(tester);
      expect(find.byKey(SessionGateKeys.loading), findsOneWidget);

      profiles.createGate!.complete();
      await tester.pumpAndSettle();

      expect(profiles.createCalls, hasLength(1));
      expect(profiles.created, ['c1']);
      expect(find.byKey(SessionGateKeys.retry), findsNothing);
      expect(app.location, AppRoutes.home);
    });

    testWidgets('作成の途中でログイン状態の購読が一時的に失敗しても、作り直さずに今のものを待つ', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()..createGate = Completer<void>();
      final auth = FakeAuthRepository(signedInUser: _customer);
      final app = await AppHarness.pump(
        tester,
        auth: auth,
        profiles: profiles,
        settle: false,
      );
      await _pumpFrames(tester);
      expect(profiles.createCalls, hasLength(1));

      // セッションの流れがプロフィールの作成を見なくなる（失敗の画面になる）。
      auth.emitError(const AuthNetworkException());
      await _pumpFrames(tester);
      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);

      // 同じアカウントのログイン状態がまた流れる。
      auth.emit(_customer);
      await _pumpFrames(tester);
      profiles.createGate!.complete();
      await tester.pumpAndSettle();

      expect(profiles.createCalls, hasLength(1));
      expect(app.location, AppRoutes.home);
    });

    testWidgets('作り終わる前に別のアカウントに切り替わったら、そのアカウントの表示名を書き換えない', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()..createGate = Completer<void>();
      final auth = FakeAuthRepository(signedInUser: _customer);
      await AppHarness.pump(
        tester,
        auth: auth,
        profiles: profiles,
        settle: false,
      );
      await _pumpFrames(tester);
      expect(profiles.createCalls.single.uid, 'c1');

      const other = AuthUser(uid: 'c2', isAnonymous: false, displayName: '佐藤');
      auth.emit(other);
      await _pumpFrames(tester);
      profiles.createGate!.complete();
      await tester.pumpAndSettle();

      // c1 の作成は終わったが、表示名は書かない。c2 は自分の表示名から作る。
      expect(auth.updatedDisplayNames, ['佐藤']);
      expect(auth.currentUser, other.copyWith(displayName: '佐藤'));
      expect(profiles.profileOf('c2')!.fields.lastName, '佐藤');
    });
  });

  group('作れなかったとき（#134 要件 29）', () {
    testWidgets('セッションの失敗の画面を出し、再試行でプロフィールの確かめと作成もやり直して、2 回目で作れればお客さんの画面に進む', (
      tester,
    ) async {
      final profiles = FakeProfileRepository()
        ..nextCreateError = const AuthNetworkException();
      final app = await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        profiles: profiles,
      );

      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
      expect(profiles.created, isEmpty);

      await tester.tap(find.byKey(SessionGateKeys.retry));
      await tester.pumpAndSettle();

      expect(profiles.createCalls, hasLength(2));
      expect(profiles.created, ['c1']);
      expect(app.location, AppRoutes.home);
      expect(_homeName(tester), '山田 さん');
    });

    testWidgets('15 秒で終わらなければ、セッションの失敗の画面を出す', (tester) async {
      final profiles = FakeProfileRepository()..hangCreates = true;
      await AppHarness.pump(
        tester,
        auth: FakeAuthRepository(signedInUser: _customer),
        profiles: profiles,
        settle: false,
      );
      await _pumpFrames(tester);
      expect(find.byKey(SessionGateKeys.loading), findsOneWidget);

      await tester.pump(customerProfileSetupTimeout);
      await tester.pumpAndSettle();

      expect(find.byKey(SessionGateKeys.retry), findsOneWidget);
    });
  });

  testWidgets('作ったあとにプロフィールのドキュメントがなくなっても、作り直さない（#134 要件 31）', (
    tester,
  ) async {
    final app = await AppHarness.pump(
      tester,
      auth: FakeAuthRepository(signedInUser: _customer),
    );

    app.profiles.deleteProfile('c1');
    await tester.pumpAndSettle();
    await app.open(AppRoutes.mypage);

    expect(app.profiles.createCalls, hasLength(1));
    expect(app.profiles.profileOf('c1'), isNull);
    expect(find.byKey(MyPageKeys.name), findsNothing);
    expect(app.location, AppRoutes.mypage);
  });
}
