// アカウント登録の画面の ViewModel の単体テスト（#202 テストの方針 1・2）。
//
// 画面は作らずに、偽物のリポジトリと固定の時計で、表示する値と操作を確かめる。
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/random/random.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/login_attempt.dart';
import 'package:reservation_app/features/auth/application/signup_profile_input.dart';
import 'package:reservation_app/features/auth/domain/auth_exception.dart';
import 'package:reservation_app/features/auth/presentation/signup_view_model.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';

import '../../../support/app_harness.dart';
import '../../../support/fake_auth_repository.dart';
import '../../../support/fixed_clock.dart';
import '../../../support/recording_logger.dart';
import '../../../support/sequence_random.dart';

/// 日本時間 2026-11-12（木）0:30（UTC では前の日）。
final DateTime _now = DateTime.parse('2026-11-12T00:30:00+09:00');

const _draft = ProfileDraft(
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '090-1234-5678',
);

const _fields = ProfileFields(
  lastName: '山田',
  firstName: '花子',
  lastNameKana: 'ヤマダ',
  firstNameKana: 'ハナコ',
  phoneNumber: '09012345678',
);

class _Subject {
  _Subject({bool useEmulator = true}) {
    container = ProviderContainer.test(
      overrides: [
        ...fakeRepositoryOverrides(auth: auth),
        clockProvider.overrideWithValue(clock),
        appEnvironmentProvider.overrideWithValue(
          AppEnvironment(useEmulator: useEmulator),
        ),
        randomProvider.overrideWithValue(SequenceRandom([0])),
        appLoggerProvider.overrideWithValue(logger),
      ],
    );
    // 画面が開いている間と同じく、購読を続ける（自動で破棄されないように）。
    subscription = container.listen(provider, (_, _) {});
  }

  final auth = FakeAuthRepository();
  final clock = FixedClock(_now);
  final logger = RecordingLogger();
  late final ProviderContainer container;
  late final ProviderSubscription<SignupUiState> subscription;

  /// この ViewModel の画面（開いた画面ごとに別の値を渡す。#271）。開き直すときは
  /// 入れ替える。
  SignupViewModelProvider provider = signupViewModelProvider(Object());

  SignupUiState get state => container.read(provider);

  SignupViewModel get viewModel => container.read(provider.notifier);

  /// 必須の欄をすべて埋める。
  void fill({
    ProfileDraft draft = _draft,
    String email = 'hanako@example.com',
    String password = 'password',
  }) {
    viewModel
      ..editField(ProfileDraftField.lastName, draft)
      ..editAccount(email: email, password: password);
  }
}

void main() {
  group('表示する値', () {
    test('最初は、入力がないので「登録する」を押せず、処理中でも失敗でもない', () {
      final subject = _Subject();

      expect(subject.state, const SignupUiState(signupEnabled: true));
      expect(subject.state.canSubmit, isFalse);
      expect(subject.state.busy, isFalse);
    });

    test('必須の欄（プロフィール・メールアドレス・パスワード）が埋まると、押せる', () {
      final subject = _Subject();

      subject.viewModel.editField(ProfileDraftField.lastName, _draft);
      expect(subject.state.canSubmit, isFalse);
      subject.viewModel.editAccount(email: 'hanako@example.com', password: '');
      expect(subject.state.canSubmit, isFalse);
      subject.viewModel.editAccount(email: ' ', password: 'password');
      expect(subject.state.canSubmit, isFalse);
      subject.viewModel.editAccount(
        email: 'hanako@example.com',
        password: 'password',
      );
      expect(subject.state.canSubmit, isTrue);
    });

    test('公開デモのビルドでは、登録できず、「登録する」を押せない', () {
      final subject = _Subject(useEmulator: false)..fill();

      expect(subject.state.signupEnabled, isFalse);
      expect(subject.state.canSubmit, isFalse);
    });

    test('生年月日のカレンダーで選べる最後の日は、日本時間の今日', () {
      final subject = _Subject();

      expect(subject.viewModel.birthDateLast(), const JstDate(2026, 11, 12));
    });

    test('開いた画面ごとに、別の入力とエラーを持つ（閉じている途中に、もう一度開いたとき。#271）', () async {
      final subject = _Subject()
        ..fill(draft: _draft.copyWith(phoneNumber: '1'));
      expect(await subject.viewModel.signUp(), isA<SignupInvalid>());

      // 前の画面が閉じきる前に、もう一度開いた。
      final provider = signupViewModelProvider(Object());
      subject.container.listen(provider, (_, _) {});
      final state = subject.container.read(provider);

      expect(state.canSubmit, isFalse);
      expect(state.errors, isEmpty);
      expect(
        await subject.container.read(provider.notifier).signUp(),
        isA<SignupInvalid>(),
      );
      expect(subject.auth.calls, isEmpty);
    });
  });

  group('登録する', () {
    test('成功すると、確かめた項目を作ったアカウントの uid と一緒に覚え、成功を返す', () async {
      final subject = _Subject()..fill();

      final result = await subject.viewModel.signUp();

      expect(result, const SignupSucceeded());
      expect(subject.auth.calls, ['signUp:hanako@example.com']);
      final uid = subject.auth.currentUser!.uid;
      expect(
        subject.container
            .read(signupProfileInputProvider.notifier)
            .fieldsFor(uid),
        _fields,
      );
      expect(subject.state.signingUp, isFalse);
      expect(subject.state.signupFailure?.error, isNull);
    });

    test('メールアドレスの前後の空白は除いて登録する', () async {
      final subject = _Subject()..fill(email: ' hanako@example.com ');

      await subject.viewModel.signUp();

      expect(subject.auth.calls, ['signUp:hanako@example.com']);
    });

    test('合わない欄があれば、登録せず、欄ごとの誤りを持ち、最初の欄を返す', () async {
      final subject = _Subject()
        ..fill(
          draft: _draft.copyWith(
            firstNameKana: 'hanako',
            phoneNumber: '12',
          ),
        );

      final result = await subject.viewModel.signUp();

      expect(
        result,
        const SignupInvalid(firstError: ProfileDraftField.firstNameKana),
      );
      expect(subject.auth.calls, isEmpty);
      expect(subject.state.errors, {
        ProfileDraftField.firstNameKana: ProfileFieldError.notKatakana,
        ProfileDraftField.phoneNumber: ProfileFieldError.invalidPhoneNumber,
      });
    });

    test('生年月日は、日本時間の今日までは通り、明日からは合わない', () async {
      final subject = _Subject()
        ..fill(draft: _draft.copyWith(birthDate: const JstDate(2026, 11, 13)));

      expect(
        await subject.viewModel.signUp(),
        const SignupInvalid(firstError: ProfileDraftField.birthDate),
      );

      subject.viewModel.editField(
        ProfileDraftField.birthDate,
        _draft.copyWith(birthDate: const JstDate(2026, 11, 12)),
      );
      expect(await subject.viewModel.signUp(), const SignupSucceeded());
    });

    test('直した欄の誤りだけを消す', () async {
      final subject = _Subject()
        ..fill(
          draft: _draft.copyWith(lastName: ' ', firstName: ' '),
        );
      // 空白だけの欄は、埋まっていないので、押せない。押せないときも、確かめは同じ。
      await subject.viewModel.signUp();
      expect(subject.state.errors.keys, [
        ProfileDraftField.lastName,
        ProfileDraftField.firstName,
      ]);

      subject.viewModel.editField(
        ProfileDraftField.lastName,
        _draft.copyWith(firstName: ' '),
      );

      expect(subject.state.errors.keys, [ProfileDraftField.firstName]);
    });

    test('入力が同じままの知らせ（カーソル・選択の移動）では、誤りを消さない（#242）', () async {
      final draft = _draft.copyWith(lastName: ' ', firstName: ' ');
      final subject = _Subject()..fill(draft: draft);
      await subject.viewModel.signUp();

      subject.viewModel.editField(ProfileDraftField.lastName, draft);

      expect(subject.state.errors.keys, [
        ProfileDraftField.lastName,
        ProfileDraftField.firstName,
      ]);
    });

    test('公開デモのビルドでは、何もせず null を返す', () async {
      final subject = _Subject(useEmulator: false)..fill();

      expect(await subject.viewModel.signUp(), isNull);
      expect(subject.auth.calls, isEmpty);
    });

    test('使用済みのメールアドレスは、失敗を持ち、入力欄の下に出す失敗になり、記録する', () async {
      final subject = _Subject()..fill();
      subject.auth.accounts['hanako@example.com'] = 'other';

      final result = await subject.viewModel.signUp();

      expect(result, isA<SignupFailed>());
      expect(
        subject.state.signupFailure?.error,
        isA<EmailAlreadyInUseException>(),
      );
      expect(subject.state.emailInUse, isTrue);
      expect(subject.state.signingUp, isFalse);
      expect(subject.logger.errors, ['新規登録できませんでした']);
    });

    test('登録を始めても、前の登録が覚えた入力は捨てない（#273）', () async {
      // 時間切れにした前の登録が、あとでアカウントを作って入力を覚えたあとに、
      // もう一度「登録する」を押す。
      final subject = _Subject()..fill();
      subject.container
          .read(signupProfileInputProvider.notifier)
          .remember(uid: 'late', fields: _fields);
      subject.auth.nextError = const EmailAlreadyInUseException();

      await subject.viewModel.signUp();

      expect(
        subject.container
            .read(signupProfileInputProvider.notifier)
            .fieldsFor('late'),
        _fields,
      );
    });

    test('失敗しても、処理中にほかの登録が覚えた入力は捨てない（#273）', () async {
      // 時間切れにした前の登録が、やり直しの処理中にアカウントを作り、入力を覚える。
      // やり直しが（使用済みのメールアドレスで）失敗しても、その入力は残す。
      final subject = _Subject()..fill();
      final gate = subject.auth.gate = Completer<void>();
      subject.auth.nextError = const EmailAlreadyInUseException();
      final retrying = subject.viewModel.signUp();
      await Future<void>.delayed(Duration.zero);
      subject.container
          .read(signupProfileInputProvider.notifier)
          .remember(uid: 'late', fields: _fields);

      gate.complete();
      expect(await retrying, isA<SignupFailed>());

      expect(
        subject.container
            .read(signupProfileInputProvider.notifier)
            .fieldsFor('late'),
        _fields,
      );
    });

    test('失敗は、入力で表示する値が変わっても同じもので、失敗するたびに新しいものになる', () async {
      final subject = _Subject()..fill();
      subject.auth.nextError = const AuthNetworkException();
      await subject.viewModel.signUp();
      final first = subject.state.signupFailure;

      subject.viewModel.editField(
        ProfileDraftField.firstName,
        _draft.copyWith(firstName: '花'),
      );
      expect(subject.state.signupFailure, same(first));

      // 同じ（const の）例外で、もう一度失敗する。
      subject.auth.nextError = const AuthNetworkException();
      await subject.viewModel.signUp();
      expect(subject.state.signupFailure, isNotNull);
      expect(subject.state.signupFailure, isNot(same(first)));
    });

    test('やり直している間も、前の失敗（使用済みのメールアドレス）を出したままにする', () async {
      final subject = _Subject()..fill();
      subject.auth.accounts['hanako@example.com'] = 'other';
      await subject.viewModel.signUp();
      final gate = subject.auth.gate = Completer<void>();

      final retrying = subject.viewModel.signUp();

      expect(subject.state.signingUp, isTrue);
      expect(subject.state.emailInUse, isTrue);
      gate.complete();
      await retrying;
    });

    group('処理中', () {
      late _Subject subject;
      late Completer<void> gate;
      late Future<SignupResult?> first;

      setUp(() {
        subject = _Subject()..fill();
        gate = subject.auth.gate = Completer<void>();
        first = subject.viewModel.signUp();
      });

      test('処理中は、「登録する」が進行表示で、どのボタンも押せない', () async {
        expect(subject.state.signingUp, isTrue);
        expect(subject.state.busy, isTrue);
        expect(subject.state.canSubmit, isFalse);
        gate.complete();
        await first;
        expect(subject.state.busy, isFalse);
        expect(subject.state.canSubmit, isTrue);
      });

      test('処理中に二度呼んでも、登録は 1 回だけで、あとの呼び出しは null を返す', () async {
        expect(await subject.viewModel.signUp(), isNull);
        gate.complete();
        await first;

        expect(subject.auth.calls, ['signUp:hanako@example.com']);
      });

      test('処理中にログインの状態が変わっても（作り直しても）、処理中のままにする', () async {
        // ほかの画面の操作で、ViewModel が watch しているログインの状態が変わる。
        unawaited(
          subject.container.read(loginAttemptProvider.notifier).tryAsStaff(),
        );
        await Future<void>.delayed(Duration.zero);

        expect(subject.state.signingUp, isTrue);
        expect(subject.state.busy, isTrue);
        gate.complete();
        await first;
      });

      test('処理中に画面を閉じても、登録は続き、結果を返す', () async {
        subject.subscription.close();
        await Future<void>.delayed(Duration.zero);
        expect(subject.container.exists(subject.provider), isFalse);
        gate.complete();

        expect(await first, const SignupSucceeded());
        expect(subject.auth.calls, ['signUp:hanako@example.com']);
      });

      test('処理中に画面を閉じたあとに失敗しても、投げずに失敗を返し、記録する', () async {
        subject.auth.nextError = const AuthNetworkException();
        subject.subscription.close();
        await Future<void>.delayed(Duration.zero);
        expect(subject.container.exists(subject.provider), isFalse);
        gate.complete();

        expect(await first, isA<SignupFailed>());
        expect(subject.logger.errors, ['新規登録できませんでした']);
      });

      group('処理中に画面を閉じて開き直す（#223）', () {
        /// 画面を閉じて ViewModel が破棄されたのを確かめてから、開き直す。
        Future<void> reopen() async {
          subject.subscription.close();
          await Future<void>.delayed(Duration.zero);
          expect(subject.container.exists(subject.provider), isFalse);
          subject.provider = signupViewModelProvider(Object());
          subject.container.listen(subject.provider, (_, _) {});
          subject.fill();
        }

        test('開き直した画面でも処理中で、もう一度は登録できない', () async {
          await reopen();

          expect(subject.state.signingUp, isTrue);
          expect(subject.state.busy, isTrue);
          expect(subject.state.canSubmit, isFalse);
          expect(await subject.viewModel.signUp(), isNull);
          gate.complete();
          await first;

          expect(subject.auth.calls, ['signUp:hanako@example.com']);
        });

        test('前の登録が失敗すると、開き直した画面でまた登録できる', () async {
          await reopen();
          subject.auth.nextError = const AuthNetworkException();
          gate.complete();
          await first;

          expect(subject.state.signingUp, isFalse);
          expect(subject.state.canSubmit, isTrue);
        });
      });

      test('処理中は、入力を合わない値に直して呼んでも、確かめずに null を返す', () async {
        subject.viewModel.editField(
          ProfileDraftField.lastNameKana,
          _draft.copyWith(lastNameKana: 'yamada'),
        );

        expect(await subject.viewModel.signUp(), isNull);
        expect(subject.state.errors, isEmpty);
        gate.complete();
        await first;
      });
    });
  });

  group('お客さんとして試す', () {
    test('ログインの状態に届き、その処理中・失敗を持つ', () async {
      final subject = _Subject(useEmulator: false);
      final gate = subject.auth.gate = Completer<void>();

      final trying = subject.viewModel.tryAsCustomer();

      expect(subject.state.tryingAsCustomer, isTrue);
      expect(subject.state.busy, isTrue);
      expect(subject.state.signingUp, isFalse);
      subject.auth.nextError = const AuthNetworkException();
      gate.complete();
      await trying;

      expect(subject.state.tryingAsCustomer, isFalse);
      expect(subject.state.loginFailure?.error, isA<AuthNetworkException>());
      expect(subject.auth.calls.single, startsWith('signInAnonymously:'));
    });

    test('ほかの画面で始めたログインの処理中も、どのボタンも押せない', () {
      final subject = _Subject()..fill();
      subject.auth.gate = Completer<void>();

      unawaited(
        subject.container.read(loginAttemptProvider.notifier).tryAsStaff(),
      );

      expect(subject.state.busy, isTrue);
      expect(subject.state.canSubmit, isFalse);
      expect(subject.state.tryingAsCustomer, isFalse);
    });
  });
}
