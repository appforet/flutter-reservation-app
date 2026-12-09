// プロフィール編集の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/domain/auth_user.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/presentation/profile_edit_view_model.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fake_profile_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';

const _uid = 'customer-1';

const _member = AuthUser(
  uid: _uid,
  isAnonymous: false,
  email: 'hanako@example.com',
  displayName: '山田　花子',
);

const _fields = ProfileFields(
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '09012345678',
  birthDate: JstDate(1980, 4, 12),
  bodyNote: '腰痛あり',
);

const _profile = CustomerProfile(memberNumber: 12, fields: _fields);

/// 日本時間 2026-11-12（木）9:00。
final DateTime _now = DateTime.parse('2026-11-12T09:00:00+09:00');

/// ViewModel を動かす準備。
class _Subject {
  _Subject({
    FakeAuthRepository? auth,
    FakeProfileRepository? profiles,
    bool useEmulator = false,
    bool open = true,
  }) : auth = auth ?? FakeAuthRepository(signedInUser: _member),
       profiles =
           profiles ?? FakeProfileRepository(profiles: {_uid: _profile}) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: this.auth, profiles: this.profiles),
        clockProvider.overrideWithValue(clock),
        appEnvironmentProvider.overrideWithValue(
          AppEnvironment(useEmulator: useEmulator),
        ),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    if (open) this.open();
  }

  /// 画面を開く。画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
  void open() => subscription = container.listen(provider, (_, _) {});

  final FakeAuthRepository auth;
  final FakeProfileRepository profiles;
  final clock = FixedClock(_now);
  final logger = RecordingLogger();
  late final ProviderContainer container;

  /// この ViewModel の画面（開いた画面ごとに別の値を渡す。#221）。
  final ProfileEditViewModelProvider provider = profileEditViewModelProvider(
    Object(),
  );
  late final ProviderSubscription<ProfileEditUiState> subscription;

  ProfileEditUiState get state => container.read(provider);

  ProfileEditViewModel get viewModel => container.read(provider.notifier);

  /// ログイン状態とプロフィールが届くまで待つ。
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  _inputTests();
  _saveTests();
  _sessionExpiredTests();

  group('表示する値', () {
    test('プロフィールが届くまでは、読み込み中で、開いたときの値はない', () {
      final subject = _Subject();

      expect(subject.state.profile.isLoading, isTrue);
      expect(subject.state.initial, isNull);
    });

    test('届いたら、その値を開いたときの値にする。あとから変わっても上書きしない（#134 要件 37）', () async {
      final subject = _Subject();
      await subject.settle();

      expect(subject.state.profile.value, _profile);
      expect(subject.state.initial, ProfileDraft.fromFields(_fields));

      // 編集のあいだに、別の端末で保存された。
      const changed = ProfileFields(
        lastName: '佐藤',
        firstName: '花子',
        lastNameKana: 'サトウ',
        firstNameKana: 'ハナコ',
        phoneNumber: '09012345678',
      );
      subject.profiles.changeProfile(_uid, changed);
      await subject.settle();

      expect(subject.state.profile.value?.fields, changed);
      expect(subject.state.initial, ProfileDraft.fromFields(_fields));
    });

    test('読めないとき（ドキュメントがない）は、読み込みの失敗', () async {
      final subject = _Subject(open: false);
      // ログインしたあと（ホームなどがプロフィールを読んでいる間に）、開く前に、
      // ドキュメントがなくなった。
      subject.container.listen(signedInCustomerProfileProvider, (_, _) {});
      await subject.settle();
      subject.profiles.deleteProfile(_uid);
      await subject.settle();
      subject.open();
      await subject.settle();

      expect(subject.state.profile.hasError, isTrue);
      expect(subject.state.loadFailed, isTrue);
      expect(subject.state.initial, isNull);
    });

    test('入れたあとに読めなくなっても、開いたときの値は残し、読み込みの失敗を出す', () async {
      final subject = _Subject();
      await subject.settle();
      expect(subject.state.loadFailed, isFalse);

      subject.profiles.deleteProfile(_uid);
      await subject.settle();

      expect(subject.state.loadFailed, isTrue);
      expect(subject.state.initial, ProfileDraft.fromFields(_fields));
    });

    test('再試行で読み直す。読めれば失敗は消える', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.deleteProfile(_uid);
      await subject.settle();
      expect(subject.state.loadFailed, isTrue);

      subject.profiles.putProfile(_uid, _profile);
      subject.viewModel.retry();
      expect(subject.state.loadFailed, isFalse);
      await subject.settle();

      expect(subject.state.loadFailed, isFalse);
      expect(subject.state.profile.value, _profile);
    });

    test('再試行でまた読めなければ、読み込みの失敗に戻る', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.deleteProfile(_uid);
      await subject.settle();

      subject.viewModel.retry();
      await subject.settle();

      expect(subject.state.loadFailed, isTrue);
      expect(subject.state.initial, ProfileDraft.fromFields(_fields));
    });

    test('メールアドレスは、ログインのアカウントのもの。お試しのお客さんは null', () async {
      final member = _Subject();
      final guest = _Subject(
        auth: FakeAuthRepository(
          signedInUser: const AuthUser(uid: _uid, isAnonymous: true),
        ),
      );
      await member.settle();
      await guest.settle();

      expect(member.state.email, 'hanako@example.com');
      expect(guest.state.email, isNull);
    });

    test('公開デモのビルドでは注意書きを出し、エミュレータに接続したビルドでは出さない', () {
      expect(_Subject().state.showDemoNotice, isTrue);
      expect(_Subject(useEmulator: true).state.showDemoNotice, isFalse);
    });
  });
}

void _inputTests() {
  group('入力', () {
    test('必須の欄がすべて埋まっているときだけ、保存できる（#134 要件 19）', () async {
      final subject = _Subject();
      await subject.settle();
      expect(subject.state.canSave, isTrue);

      subject.viewModel.editField(
        ProfileDraftField.lastName,
        ProfileDraft.fromFields(_fields).copyWith(lastName: '  '),
      );

      expect(subject.state.canSave, isFalse);
    });

    test('開いたときの値から変わったかは、保存する値で比べる（PR #141 のレビュー）', () async {
      final subject = _Subject();
      await subject.settle();
      final initial = ProfileDraft.fromFields(_fields);
      expect(subject.state.changed, isFalse);

      // 電話番号にハイフンを足しただけ・前後に空白を足しただけなら、変えていない。
      subject.viewModel.editField(
        ProfileDraftField.phoneNumber,
        initial.copyWith(phoneNumber: '090-1234-5678', lastName: ' 山田 '),
      );
      expect(subject.state.changed, isFalse);

      subject.viewModel.editField(
        ProfileDraftField.firstName,
        initial.copyWith(firstName: '花'),
      );
      expect(subject.state.changed, isTrue);

      // 確かめに通らない入力は、元の値と違えば変えたもの。
      subject.viewModel.editField(
        ProfileDraftField.phoneNumber,
        initial.copyWith(phoneNumber: '123'),
      );
      expect(subject.state.changed, isTrue);
    });

    test('生年月日のカレンダーの最後の日は、呼んだときの日本時間の今日', () {
      final subject = _Subject();
      subject.clock.current = DateTime.parse('2026-11-12T23:59:00+09:00');
      expect(subject.viewModel.birthDateLast(), const JstDate(2026, 11, 12));

      subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      expect(subject.viewModel.birthDateLast(), const JstDate(2026, 11, 13));
    });

    test('最初の値を入れる前は、変わっていない', () {
      final subject = _Subject();

      subject.viewModel.editField(
        ProfileDraftField.lastName,
        const ProfileDraft(lastName: '山田'),
      );

      expect(subject.state.changed, isFalse);
    });

    test('開いた画面ごとに、別の入力とエラーを持つ（閉じている途中に、もう一度開いたとき。#221）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editField(
        ProfileDraftField.lastName,
        ProfileDraft.fromFields(
          _fields,
        ).copyWith(lastName: '佐藤', phoneNumber: '1'),
      );
      await subject.viewModel.save();

      // 前の画面が閉じきる前に、もう一度開いた。
      final provider = profileEditViewModelProvider(Object());
      subject.container.listen(provider, (_, _) {});
      await subject.settle();
      final state = subject.container.read(provider);

      expect(state.initial, ProfileDraft.fromFields(_fields));
      expect(state.changed, isFalse);
      expect(state.errors, isEmpty);
      expect(
        await subject.container.read(provider.notifier).save(),
        const ProfileSaveResult.unchanged(),
      );
      expect(subject.profiles.updateCalls, isEmpty);
    });
  });
}

void _saveTests() {
  group('保存', () {
    test('確かめに通らなければ、書き込まずに、欄ごとの誤りと最初の欄を返す（#134 要件 20）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editField(
        ProfileDraftField.phoneNumber,
        ProfileDraft.fromFields(
          _fields,
        ).copyWith(firstNameKana: 'Hanako', phoneNumber: '123'),
      );

      final result = await subject.viewModel.save();

      expect(
        result,
        const ProfileSaveInvalid(firstError: ProfileDraftField.firstNameKana),
      );
      expect(subject.state.errors.keys, [
        ProfileDraftField.firstNameKana,
        ProfileDraftField.phoneNumber,
      ]);
      expect(subject.profiles.updateCalls, isEmpty);
    });

    test('入力が変わった欄のエラーだけを消す', () async {
      final subject = _Subject();
      await subject.settle();
      final draft = ProfileDraft.fromFields(
        _fields,
      ).copyWith(firstNameKana: 'Hanako', phoneNumber: '123');
      subject.viewModel.editField(ProfileDraftField.phoneNumber, draft);
      await subject.viewModel.save();

      subject.viewModel.editField(
        ProfileDraftField.firstNameKana,
        draft.copyWith(firstNameKana: 'ハナコ'),
      );

      expect(subject.state.errors.keys, [ProfileDraftField.phoneNumber]);
    });

    test('入力が同じままの知らせ（カーソル・選択の移動）では、エラーを消さない（#242）', () async {
      final subject = _Subject();
      await subject.settle();
      final draft = ProfileDraft.fromFields(
        _fields,
      ).copyWith(firstNameKana: 'Hanako', phoneNumber: '123');
      subject.viewModel.editField(ProfileDraftField.phoneNumber, draft);
      await subject.viewModel.save();

      subject.viewModel.editField(ProfileDraftField.firstNameKana, draft);

      expect(subject.state.errors.keys, [
        ProfileDraftField.firstNameKana,
        ProfileDraftField.phoneNumber,
      ]);
    });

    test('生年月日は、日本時間の今日までなら保存し、明日なら誤りにする（#134 要件 24）', () async {
      final subject = _Subject();
      await subject.settle();
      // 日本時間 2026-11-12 の 23:59。
      subject.clock.current = DateTime.parse('2026-11-12T23:59:00+09:00');
      final initial = ProfileDraft.fromFields(_fields);

      subject.viewModel.editField(
        ProfileDraftField.birthDate,
        initial.copyWith(birthDate: const JstDate(2026, 11, 13)),
      );
      expect(
        await subject.viewModel.save(),
        const ProfileSaveInvalid(firstError: ProfileDraftField.birthDate),
      );

      subject.viewModel.editField(
        ProfileDraftField.birthDate,
        initial.copyWith(birthDate: const JstDate(2026, 11, 12)),
      );
      expect(await subject.viewModel.save(), const ProfileSaveSucceeded());
      expect(
        subject.profiles.updateCalls.single.fields.birthDate,
        const JstDate(2026, 11, 12),
      );

      // 日付が変わった（日本時間 2026-11-13 の 0:00）あとなら、13 日も保存できる。
      subject.clock.current = DateTime.parse('2026-11-13T00:00:00+09:00');
      subject.viewModel.editField(
        ProfileDraftField.birthDate,
        initial.copyWith(birthDate: const JstDate(2026, 11, 13)),
      );
      expect(await subject.viewModel.save(), const ProfileSaveSucceeded());
    });

    test('書き込みに失敗したら、失敗（WriteException）を返し、記録する（#134 要件 41）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.nextUpdateError = const WriteNetworkException();
      subject.viewModel.editField(
        ProfileDraftField.firstName,
        ProfileDraft.fromFields(_fields).copyWith(firstName: '花'),
      );

      final result = await subject.viewModel.save();

      expect(result, isA<ProfileSaveFailed>());
      expect(
        (result! as ProfileSaveFailed).error,
        isA<WriteNetworkException>(),
      );
      expect(subject.logger.errors, ['プロフィールを保存できませんでした']);
    });

    test('書き込みに失敗したあとは、処理中ではなくなり、もう一度保存できる', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.nextUpdateError = const WriteNetworkException();
      subject.viewModel.editField(
        ProfileDraftField.firstName,
        ProfileDraft.fromFields(_fields).copyWith(firstName: '花'),
      );
      expect(await subject.viewModel.save(), isA<ProfileSaveFailed>());

      expect(subject.state.saving, isFalse);
      expect(subject.state.canSave, isTrue);
      expect(await subject.viewModel.save(), const ProfileSaveSucceeded());
      expect(subject.profiles.profileOf(_uid)?.fields.firstName, '花');
    });

    test('変更がなければ、書き込まずに「変更なし」を返す（#134 要件 39）', () async {
      final subject = _Subject();
      await subject.settle();
      // 保存する値が同じなら（電話番号のハイフンだけ）、変更なし。
      subject.viewModel.editField(
        ProfileDraftField.phoneNumber,
        ProfileDraft.fromFields(_fields).copyWith(phoneNumber: '090-1234-5678'),
      );

      expect(await subject.viewModel.save(), const ProfileSaveUnchanged());
      expect(subject.profiles.updateCalls, isEmpty);
    });

    test('ログインしていない（ログアウトの途中など）ときは、書き込まずに、そう返す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editField(
        ProfileDraftField.firstName,
        ProfileDraft.fromFields(_fields).copyWith(firstName: '花'),
      );
      subject.auth.emit(null);
      await subject.settle();

      expect(await subject.viewModel.save(), const ProfileSaveNotSignedIn());
      expect(subject.profiles.updateCalls, isEmpty);
    });

    test('処理中は saving で、保存できない。二度目の呼び出しは何もせず null（書き込みは 1 回）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.updateGate = Completer<void>();
      subject.viewModel.editField(
        ProfileDraftField.firstName,
        ProfileDraft.fromFields(_fields).copyWith(firstName: '花'),
      );

      final first = subject.viewModel.save();
      await subject.settle();
      expect(subject.state.saving, isTrue);
      expect(subject.state.canSave, isFalse);

      expect(await subject.viewModel.save(), isNull);

      subject.profiles.updateGate!.complete();
      expect(await first, const ProfileSaveSucceeded());
      expect(subject.profiles.updateCalls, hasLength(1));
      expect(subject.state.saving, isFalse);
      expect(subject.state.canSave, isTrue);
    });

    test('保存の間に画面を閉じても、書き込みを続けて結果を返す', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.updateGate = Completer<void>();
      subject.viewModel.editField(
        ProfileDraftField.firstName,
        ProfileDraft.fromFields(_fields).copyWith(firstName: '花'),
      );

      final saving = subject.viewModel.save();
      await subject.settle();
      subject.subscription.close();
      await subject.settle();
      expect(subject.container.exists(subject.provider), isFalse);

      subject.profiles.updateGate!.complete();
      expect(await saving, const ProfileSaveSucceeded());
      expect(subject.profiles.profileOf(_uid)?.fields.firstName, '花');
    });

    test('処理中にプロフィールが更新されても、処理中のまま（#202 技術的な決定 7）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.profiles.updateGate = Completer<void>();
      final edited = ProfileDraft.fromFields(_fields).copyWith(firstName: '花');
      subject.viewModel.editField(ProfileDraftField.firstName, edited);

      final saving = subject.viewModel.save();
      await subject.settle();
      // 別の端末で保存されて、build が走り直した。
      subject.profiles.changeProfile(
        _uid,
        _fields.copyWith(bodyNote: '肩こり'),
      );
      await subject.settle();

      expect(subject.state.profile.value?.fields.bodyNote, '肩こり');
      expect(subject.state.saving, isTrue);
      expect(subject.state.canSave, isFalse);
      expect(subject.state.changed, isTrue);
      expect(await subject.viewModel.save(), isNull);

      subject.profiles.updateGate!.complete();
      await saving;
      expect(subject.profiles.updateCalls, hasLength(1));
    });

    test('処理中でないときにプロフィールが更新されても、欄ごとの誤りと編集中の入力は残る（#202 技術的な決定 7）', () async {
      final subject = _Subject();
      await subject.settle();
      subject.viewModel.editField(
        ProfileDraftField.phoneNumber,
        ProfileDraft.fromFields(
          _fields,
        ).copyWith(firstName: '花', phoneNumber: '123'),
      );
      await subject.viewModel.save();
      expect(subject.state.errors.keys, [ProfileDraftField.phoneNumber]);

      // 別の端末で保存されて、build が走り直した。
      subject.profiles.changeProfile(
        _uid,
        _fields.copyWith(bodyNote: '肩こり'),
      );
      await subject.settle();

      expect(subject.state.profile.value?.fields.bodyNote, '肩こり');
      expect(subject.state.errors.keys, [ProfileDraftField.phoneNumber]);
      expect(subject.state.changed, isTrue);
      expect(subject.state.canSave, isTrue);
      expect(subject.state.initial, ProfileDraft.fromFields(_fields));
    });
  });
}

void _sessionExpiredTests() {
  group('認証の失効のあとのログアウト（#202 要件 13）', () {
    test('画面を閉じて ViewModel が破棄されたあとに呼んでも、ログアウトする（#99）', () async {
      final subject = _Subject();
      await subject.settle();
      final signOut = subject.viewModel.signOutAfterSessionExpired;
      // 書き込みの間に、画面を閉じた。
      subject.subscription.close();
      await subject.settle();
      expect(subject.container.exists(subject.provider), isFalse);

      await signOut();

      expect(subject.auth.calls, contains('signOut'));
    });

    test('ログアウトできなかったときは、記録して、失敗を投げる', () async {
      final subject = _Subject();
      await subject.settle();
      subject.auth.signOutError = const AuthNetworkException();

      await expectLater(
        subject.viewModel.signOutAfterSessionExpired(),
        throwsA(isA<AuthNetworkException>()),
      );
      expect(subject.logger.errors, ['認証の失効のあと、ログアウトできませんでした']);
    });
  });
}
