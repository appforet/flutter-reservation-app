import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/environment/app_environment.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/app_session_provider.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/profile/application/profile_service.dart';
import 'package:reservation_app/features/profile/application/signed_in_customer_profile_provider.dart';
import 'package:reservation_app/features/profile/data/profile_repository.dart';
import 'package:reservation_app/features/profile/domain/customer_profile.dart';
import 'package:reservation_app/features/profile/domain/profile_draft.dart';
import 'package:reservation_app/features/profile/domain/profile_input.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_edit_view_model.freezed.dart';
part 'profile_edit_view_model.g.dart';

/// プロフィール編集の画面（`ProfileEditPage`）に出す値。
@freezed
abstract class ProfileEditUiState with _$ProfileEditUiState {
  const factory ProfileEditUiState({
    /// 保存済みのプロフィールの読み込みの状態。
    required AsyncValue<CustomerProfile> profile,

    /// 開いたときの値（入力欄に入れる値）。最初の読み込みまでは `null`。
    ProfileDraft? initial,

    /// ログインのアカウントのメールアドレス（読むだけの欄に出す）。お試しのお客さんなど、
    /// ないときは `null`（画面は「未登録」と出す）。
    String? email,

    /// 公開デモのビルドの、本物の情報を入れないようにという注意書きを出すか。
    @Default(false) bool showDemoNotice,

    /// 「保存する」を押せるか（必須の欄が埋まっていて、保存の処理中でない）。
    @Default(false) bool canSave,

    /// 入力が、開いたときの値から変わっているか（離れる前に D-09 を出すか。#134 要件 42）。
    @Default(false) bool changed,

    /// 保存の処理中か（入力と戻るを止める。#134 要件 40）。
    @Default(false) bool saving,

    /// 「保存する」を押したときに見つかった、欄ごとの誤り（欄の下にエラーの文を出す）。
    @Default({}) Map<ProfileDraftField, ProfileFieldError> errors,
  }) = _ProfileEditUiState;
  const ProfileEditUiState._();

  /// 読めなかった（読み直している途中ではない）か。最初の値を入れたあとは、入力欄の上に
  /// エラーと「再試行」を出す。
  bool get loadFailed => profile.hasError && !profile.isLoading;
}

/// 「保存する」の結果（#202 要件 14）。画面は、これを見て、移動・通知を決める。
@freezed
sealed class ProfileSaveResult with _$ProfileSaveResult {
  /// 確かめに通らなかった（書き込んでいない）。[firstError] は、合わない欄のうち
  /// 最初の欄（フォーカスと表示を移す。#134 要件 20）。
  const factory ProfileSaveResult.invalid({
    required ProfileDraftField firstError,
  }) = ProfileSaveInvalid;

  /// 変更がなかった（書き込んでいない。#134 要件 39）。
  const factory ProfileSaveResult.unchanged() = ProfileSaveUnchanged;

  /// ログインしていない（ログアウトの途中など。書き込んでいない）。
  const factory ProfileSaveResult.notSignedIn() = ProfileSaveNotSignedIn;

  /// 保存できた。
  const factory ProfileSaveResult.succeeded() = ProfileSaveSucceeded;

  /// 書き込みに失敗した。[error] は `WriteException`（認証の失効を含む）。
  const factory ProfileSaveResult.failed(Object error) = ProfileSaveFailed;
}

/// プロフィール編集の ViewModel（#202 要件 1〜3）。表示する値（[ProfileEditUiState]）と、
/// 画面から呼ぶ操作を持つ。
///
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間にもう一度開いても、前の画面の入力・エラーを引き継がないようにするため（#221。
/// `MenuEditViewModel` と同じ形）。
///
/// - 入力欄の文字・フォーカスは画面が持ち、変わるたびに [editField] で受け取る。
///   入力チェックの結果と、保存できるかどうかは、ここで決める（#202 要件 12）。
/// - 画面の移動・ダイアログ・通知は、画面が [save] の結果を見て出す（#202 要件 13・14）。
/// - 時刻は、使うときに時計を読む（生年月日の「今日」。#202 要件 18）。
@riverpod
class ProfileEditViewModel extends _$ProfileEditViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。build が watch しているプロフィールが更新されても、
  // 入力・エラー・保存の処理中が消えないようにするため。

  /// 「保存する」を押したときに見つかった、欄ごとの誤り。
  Map<ProfileDraftField, ProfileFieldError> _errors = const {};

  /// 保存の処理中か。
  bool _saving = false;

  /// 開いたときの値の元にした、保存済みのプロフィールの項目。最初の読み込みまでは `null`。
  ProfileFields? _initialFields;

  /// 今の入力（入力欄の文字は画面が持ち、変わるたびに [editField] で受け取る）。
  ProfileDraft _draft = const ProfileDraft();

  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  @override
  ProfileEditUiState build(Object page) {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    final profile = ref.watch(signedInCustomerProfileProvider);
    // 一度入れた値は、編集のあいだにプロフィールが変わっても上書きしない（#134 要件 37）。
    if (profile case AsyncData(:final value) when _initialFields == null) {
      _initialFields = value.fields;
      _draft = ProfileDraft.fromFields(value.fields);
    }
    final initialFields = _initialFields;
    return _withInput(
      ProfileEditUiState(
        profile: profile,
        email: ref.watch(authUserProvider).value?.email,
        // 公開デモでは、デモ用スタッフアカウントを公開していて、スタッフはプロフィールを
        // 読めるので、本物の情報を入れないよう注意を出す。
        showDemoNotice: !ref.watch(appEnvironmentProvider).useEmulator,
        initial: initialFields == null
            ? null
            : ProfileDraft.fromFields(initialFields),
      ),
    );
  }

  /// [base] に、入力から決まる値を入れる。
  ProfileEditUiState _withInput(ProfileEditUiState base) => base.copyWith(
    saving: _saving,
    canSave: !_saving && _draft.requiredFilled,
    changed: _changed,
    errors: _errors,
  );

  /// 入力が、開いたときの値から変わっているか。
  ///
  /// 保存のときと同じく、保存する値（前後の空白を除き、カタカナに変え、電話番号を数字
  /// だけにしたもの）で比べる。電話番号にハイフンを足しただけなら、変えていない
  /// （PR #141 のレビュー）。確かめに通らない入力は、元の値と違えば変えたものとする。
  bool get _changed {
    final initialFields = _initialFields;
    if (initialFields == null) return false;
    if (_draft == ProfileDraft.fromFields(initialFields)) return false;
    final fields = _draft.check(now: ref.read(clockProvider).now()).fields;
    return fields == null || fields != initialFields;
  }

  /// 入力欄 [field] が変わったと、欄が知らせた。[draft] は、そのときのすべての入力。
  ///
  /// 入力が変わっていれば、知らせた欄のエラーを消す（もう一度「保存する」を押したときに
  /// 確かめ直す）。欄は、文字が同じままカーソル・選択が動いたときにも知らせるが、
  /// そのときはエラーを残す。この知らせは、欄を押したときのほか、欄がフォーカスを得た
  /// ときにも来る（デスクトップと Web では文字をすべて選び、ほかでも、一度もフォーカス
  /// していない欄はカーソルを末尾に置く）。「保存する」を押すと合わない欄にフォーカスを
  /// 移すので、ここで消すと、出したばかりのエラーが消える（#242）。
  void editField(ProfileDraftField field, ProfileDraft draft) {
    if (draft == _draft) return;
    _draft = draft;
    if (_errors.containsKey(field)) _errors = {..._errors}..remove(field);
    state = _withInput(state);
  }

  /// 生年月日のカレンダーで選べる最後の日（日本時間の今日）。カレンダーを開くときに呼ぶ。
  JstDate birthDateLast() => birthDateLastOf(ref.read(clockProvider).now());

  /// 今の入力を確かめて、保存する（#134 要件 39〜41）。
  ///
  /// 保存の処理中は、何もせず `null` を返す（二度押し）。保存の間に画面が閉じて
  /// ViewModel が破棄されても、書き込みは続け、結果を返す。
  Future<ProfileSaveResult?> save() async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_saving) return null;
    final checked = _draft.check(now: ref.read(clockProvider).now());
    final fields = checked.fields;
    if (fields == null) {
      _errors = checked.errors;
      state = _withInput(state);
      return ProfileSaveInvalid(firstError: checked.errors.keys.first);
    }
    // 変更がなければ、書き込まない（#134 要件 39）。
    if (fields == _initialFields) return const ProfileSaveUnchanged();
    final uid = ref.read(signedInUidProvider);
    if (uid == null) return const ProfileSaveNotSignedIn();
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final service = ref.read(profileServiceProvider);
    _setSaving(true);
    final saved = await runWriteForState(
      logger: _logger,
      failureMessage: 'プロフィールを保存できませんでした',
      write: () => service.saveProfile(uid: uid, fields: fields),
    );
    if (ref.mounted) _setSaving(false);
    return switch (saved) {
      AsyncError(:final error) => ProfileSaveFailed(error),
      _ => const ProfileSaveSucceeded(),
    };
  }

  void _setSaving(bool saving) {
    _saving = saving;
    state = _withInput(state);
  }

  /// 書き込みで認証の失効が分かったあとに、ログアウトする（D-11 を閉じたあと。
  /// 画面が `WriteFailureHandler` に渡す。#202 要件 13）。
  ///
  /// 書き込みの間に画面を閉じても呼べる（`ref` を使わない）。失敗は記録して、そのまま
  /// 投げる（`WriteFailureHandler` が保存できなかったことを知らせる）。
  Future<void> signOutAfterSessionExpired() async {
    try {
      await _authService.signOutAfterSessionExpired();
    } on Object catch (error, stackTrace) {
      _logger.error(
        '認証の失効のあと、ログアウトできませんでした',
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// プロフィールを読み直す（「再試行」）。
  void retry() => ref.invalidate(customerProfileProvider);
}
