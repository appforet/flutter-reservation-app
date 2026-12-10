import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/clock/clock.dart';
import 'package:reservation_app/core/clock/refresh_scheduler.dart';
import 'package:reservation_app/core/errors/write_exception.dart';
import 'package:reservation_app/core/firebase/write_state.dart';
import 'package:reservation_app/core/logging/app_logger.dart';
import 'package:reservation_app/core/store/store_id.dart';
import 'package:reservation_app/core/time/jst.dart';
import 'package:reservation_app/features/auth/application/auth_service.dart';
import 'package:reservation_app/features/store_settings/application/settings_impact_service.dart';
import 'package:reservation_app/features/store_settings/data/store_settings_repository.dart';
import 'package:reservation_app/features/store_settings/domain/booking_rules.dart';
import 'package:reservation_app/features/store_settings/domain/business_hours.dart';
import 'package:reservation_app/features/store_settings/domain/closed_days.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'schedule_view_model.freezed.dart';
part 'schedule_view_model.g.dart';

/// 営業時間・予約枠の画面（`SchedulePage`）に出す値。
///
/// 読み込み中・失敗・再試行は、今と同じく部分ごと（営業時間・予約の決まり・休業日）に
/// 出すので、部分ごとに [AsyncValue] を持つ（#202 要件 2）。
@freezed
abstract class ScheduleUiState with _$ScheduleUiState {
  const factory ScheduleUiState({
    /// 保存済みの営業時間。
    required AsyncValue<BusinessHours> businessHours,

    /// 予約の決まりの設定（予約枠の間隔を含む。#112）。
    required AsyncValue<BookingRules> bookingRules,

    /// 休業日の欄の「今日」（日本時間）。一覧には、この日以降の休業日を出す。
    /// 今年でない日は、年を付けて出す。
    required JstDate today,

    /// [today] 以降の休業日（日付の順）。
    required AsyncValue<List<JstDate>> closedDates,

    /// 画面で編集している営業時間（曜日ごとの欄に出す）。最初の読み込みまでは `null`。
    BusinessHours? businessHoursDraft,

    /// 編集している営業時間を保存できるか（[BusinessHours.canSave]）。処理中かどうかは
    /// [savingBusinessHours]。
    @Default(false) bool canSaveBusinessHours,

    /// 営業時間の保存の処理中か（件数の数え上げを含む。確認を出している間は含まない）。
    @Default(false) bool savingBusinessHours,

    /// 休業日の追加・削除の処理中か（営業時間と同じ）。
    @Default(false) bool savingClosedDays,

    /// 予約の決まりの保存の処理中か。
    @Default(false) bool savingBookingRules,
  }) = _ScheduleUiState;
}

/// 変更にかかる予約が [count] 件あるときに、保存するかを確かめる（要件 53）。
/// 保存するなら `true`。画面が、確認のダイアログを出して答える（#202 要件 13）。
typedef ConfirmSettingsImpact = Future<bool> Function(int count);

/// 営業時間・休業日・予約の決まりの書き込みの結果（#202 要件 14）。画面は、これを見て、
/// 通知を決める。
@freezed
sealed class ScheduleWriteResult with _$ScheduleWriteResult {
  /// 書き込んだ（画面下部に「保存しました」を出す）。
  const factory ScheduleWriteResult.succeeded() = ScheduleWriteSucceeded;

  /// 予約への影響の確認で「戻る」を選んだ（書き込んでいない）。
  const factory ScheduleWriteResult.declined() = ScheduleWriteDeclined;

  /// 件数の数え上げか書き込みに失敗した。[error] は [WriteException]（認証の失効を含む）。
  const factory ScheduleWriteResult.failed(Object error) = ScheduleWriteFailed;
}

/// 営業時間・予約枠の画面の、3 つの保存。処理中を別々に持つ（#202 要件 26）。
enum _Write { businessHours, closedDays, bookingRules }

/// 営業時間・予約枠の ViewModel（#202 要件 1〜3・23・26）。表示する値
/// （[ScheduleUiState]）と、画面から呼ぶ操作を持つ。
///
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間にもう一度開いても、前の画面で編集していた営業時間を引き継がないようにするため
/// （#271。`ProfileEditViewModel` と同じ形）。
///
/// - 3 つの保存（営業時間・休業日・予約の決まり）は、処理中を別々に持ち、互いに独立に
///   動く（1 つが処理中でも、ほかの 2 つは保存できる。#202 要件 26）。
/// - 保存の間に画面を離れると、この ViewModel は破棄されて状態は残らないので、失敗の
///   表示は、操作が返した結果で行う（#87 要件 36）。何もしなかったときは `null` を返す。
/// - 営業時間の編集中の値も、ここで持つ（スイッチと時刻の選択だけで、入力欄の文字は
///   ないため。#202 要件 12）。届いた営業時間は、編集の途中なら入力した内容を消さない。
/// - 開いたまま日本時間の日付が変わったら、休業日の欄の「今日」を求め直す（過ぎた日を
///   一覧と日付の選択に残さない。#202 要件 18）。アプリが前面に戻ったときも、日付が
///   変わっていれば求め直す（[refreshIfDayChanged]、#274）。
@riverpod
class ScheduleViewModel extends _$ScheduleViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7）。build が watch している設定が更新されても、処理中の表示と
  // 二度押しの止めが消えないようにするため。

  /// 画面で編集している営業時間。最初の読み込みまでは `null`。
  BusinessHours? _draft;

  /// [_draft] の元にした、保存済みの営業時間。
  BusinessHours? _saved;

  /// 処理中の保存。
  final _saving = <_Write>{};

  /// 予約への影響の確認を出している間の保存。二度押しを防ぐ（処理中には入れない。
  /// 確認を出している間は、ボタンの進行表示を出さないため）。
  final _confirming = <_Write>{};

  /// 開いたまま日付が変わったときに、「今日」を求め直すためのタイマー。
  late final _dayChange = RefreshScheduler(onRefresh: _onDayChange);

  /// 認証のサービスと記録。画面を閉じたあと（ViewModel が破棄されたあと）に
  /// [signOutAfterSessionExpired] が呼ばれても動くよう、build で先に取り出しておく。
  late AuthService _authService;
  late AppLogger _logger;

  /// 時計。購読が戻ったとき（`ref` を使えない）にも読めるよう、build で取り出しておく。
  late Clock _clock;

  @override
  ScheduleUiState build(Object page) {
    _authService = ref.read(authServiceProvider);
    _logger = ref.read(appLoggerProvider);
    _clock = ref.read(clockProvider);
    ref
      // 破棄のときと、build が走り直すとき。走り直した build で仕掛け直す。
      ..onDispose(_dayChange.cancel)
      // 画面を閉じて（最後の購読がなくなって）から自動で破棄されるまでの間も、
      // タイマーを残さない。破棄の前にまた購読されたら、仕掛け直す。
      ..onCancel(_dayChange.pause)
      ..onResume(() => _dayChange.resume(now: _clock.now()));
    // 一覧に出すのは、今日以降の休業日。今日ごとに別の購読になるので、0 時をまたいだ
    // ときは、新しい今日からの一覧が届くまで、いったん読み込み中の表示になる（前日を
    // 含む古い一覧は出し続けない）。
    final now = _clock.now();
    final today = JstDate.fromInstant(now);
    _dayChange.schedule(now: now);
    final businessHours = ref.watch(businessHoursProvider);
    if (businessHours case AsyncData(:final value)) _receive(value);
    return ScheduleUiState(
      businessHours: businessHours,
      businessHoursDraft: _draft,
      canSaveBusinessHours: _draft?.canSave ?? false,
      bookingRules: ref.watch(bookingRulesProvider),
      today: today,
      closedDates: ref.watch(upcomingClosedDatesProvider(today)),
      savingBusinessHours: _saving.contains(_Write.businessHours),
      savingClosedDays: _saving.contains(_Write.closedDays),
      savingBookingRules: _saving.contains(_Write.bookingRules),
    );
  }

  /// 保存済みの営業時間 [hours] が届いたら、編集の元にする。
  ///
  /// 編集していなければ、届いた値をそのまま出す（他の方が変えた設定も反映する）。
  /// 編集の途中なら、入力した内容を消さない。
  void _receive(BusinessHours hours) {
    final saved = BusinessHours.editable(hours);
    if (_draft == null || _draft == _saved) _draft = saved;
    _saved = saved;
  }

  /// 曜日 [weekday] の営業時間の欄が [hours] に変わった。
  void editDay(int weekday, DayHours hours) {
    final draft = _draft;
    if (draft == null) return;
    final next = draft.withDay(weekday, hours);
    if (next == draft) return;
    _draft = next;
    state = state.copyWith(
      businessHoursDraft: next,
      canSaveBusinessHours: next.canSave,
    );
  }

  /// [write] の処理中か、確認を出している間か。
  bool _busy(_Write write) =>
      _saving.contains(write) || _confirming.contains(write);

  /// アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末のスリープ中に Timer が
  /// 進まない。#274。お店の画面の #229 と同じ形）。
  ///
  /// 日本時間の日付が変わっていたら、タイマーを待たずに「今日」を求め直す
  /// （[_onDayChange]。編集している営業時間は消さない）。変わっていなければ、表示は
  /// そのままにし、次の 0:00 のタイマーだけを今の時刻で仕掛け直す（スリープの間の遅れを
  /// 残さない）。
  void refreshIfDayChanged() {
    if (!ref.mounted) return;
    final now = _clock.now();
    if (JstDate.fromInstant(now) != state.today) {
      _onDayChange();
      return;
    }
    _dayChange
      ..cancel()
      ..schedule(now: now);
  }

  /// 日本時間の日付が変わった。「今日」を求め直す。
  void _onDayChange() {
    if (ref.mounted) ref.invalidateSelf();
  }

  /// 営業時間を読み直す（「再試行」）。
  void retryBusinessHours() => ref.invalidate(businessHoursProvider);

  /// 予約の決まりの設定を読み直す（「再試行」）。
  void retryBookingRules() => ref.invalidate(bookingRulesProvider);

  /// 今日以降の休業日を読み直す（「再試行」）。
  void retryClosedDates() =>
      ref.invalidate(upcomingClosedDatesProvider(state.today));

  /// 休業日の日付の選択で選べる最初の日（日本時間の今日）。日付の選択を開くときに呼ぶ。
  ///
  /// 押した時点の時計から今日を求める（開いたまま 0 時をまたいでも、前日を選ばせない）。
  JstDate closedDayFirstSelectable() => JstDate.fromInstant(_clock.now());

  /// 編集している営業時間を保存する。まだ読み込んでいない、保存できない内容
  /// （[BusinessHours.canSave] が `false`）、処理中・確認中の二度目は何もしない。
  /// 確認で「戻る」なら保存せず、編集している内容はそのまま残す。
  ///
  /// 保存の前に、いま保存されている設定から編集している内容に変えることで、新しく
  /// 営業時間の外・定休日にかかる予約済みの予約を [SettingsImpactService] で数え、
  /// 1 件以上なら [confirm] で確かめる（要件 53）。
  Future<ScheduleWriteResult?> saveBusinessHours({
    required ConfirmSettingsImpact confirm,
  }) async {
    final hours = _draft;
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_busy(_Write.businessHours) || hours == null || !hours.canSave) {
      return null;
    }
    return _writeAfterImpactCheck(
      _Write.businessHours,
      count: (service) => service.countAffectedByBusinessHours(hours),
      confirm: confirm,
      failureMessage: '営業時間を保存できませんでした',
      write: (repository, storeId) =>
          repository.saveBusinessHours(storeId: storeId, hours: hours),
    );
  }

  /// [date] を休業日に追加する。過去の日付（要件 50）や、処理中・確認中の二度目は何もしない。
  ///
  /// 「今日」は、画面を開いたときではなく、追加する時点の時計から求める
  /// （開いたまま 0 時をまたいでも、前日を追加しない）。
  ///
  /// 追加の前に、その日に新しくかかる予約済みの予約を [SettingsImpactService] で数え、
  /// 1 件以上なら [confirm] で確かめる（要件 53）。
  Future<ScheduleWriteResult?> addClosedDate(
    JstDate date, {
    required ConfirmSettingsImpact confirm,
  }) async {
    if (_busy(_Write.closedDays)) return null;
    final today = JstDate.fromInstant(_clock.now());
    if (!canAddClosedDate(date, today: today)) return null;
    return _writeAfterImpactCheck(
      _Write.closedDays,
      count: (service) => service.countAffectedByClosedDate(date),
      confirm: confirm,
      failureMessage: '休業日を追加できませんでした',
      write: (repository, storeId) =>
          repository.addClosedDate(storeId: storeId, date: date),
    );
  }

  /// [date] を休業日から外す。処理中・確認中の二度目は何もしない。
  /// 休業日を外しても予約にはかからないので、確認は出さない。
  Future<ScheduleWriteResult?> removeClosedDate(JstDate date) async {
    if (_busy(_Write.closedDays)) return null;
    return _writeWhileSaving(
      _Write.closedDays,
      failureMessage: '休業日を削除できませんでした',
      write: (repository, storeId) =>
          repository.removeClosedDate(storeId: storeId, date: date),
    );
  }

  /// 予約の決まりの設定を保存する（4 つのフィールドをまとめて書く）。処理中の二度目は
  /// 何もしない。
  ///
  /// 選んだときにすぐ保存する（休業日の削除と同じ。#112 要件 4）。入っている予約を
  /// 消したり動かしたりしないので、予約にかかるかの確認は出さない（#112 要件 5）。
  ///
  /// 保存の直前の値（読めていなければ、画面が選んだ時点の値 [current]）に、[change] で
  /// 選んだ項目だけを差し替えて書く（選んでいる間に、ほかの端末でほかの設定が変わって
  /// いても元に戻さない）。今と同じ値なら書かない（`null` を返す）。
  Future<ScheduleWriteResult?> saveBookingRules(
    BookingRules current,
    BookingRules Function(BookingRules latest) change,
  ) async {
    if (_busy(_Write.bookingRules)) return null;
    final latest = ref.read(bookingRulesProvider).value ?? current;
    final rules = change(latest);
    if (rules == latest) return null;
    return _writeWhileSaving(
      _Write.bookingRules,
      failureMessage: '予約の決まりの設定を保存できませんでした',
      write: (repository, storeId) =>
          repository.saveBookingRules(storeId: storeId, rules: rules),
    );
  }

  /// [write] の処理中を変え、表示する値に入れ直す。
  void _setSaving(_Write write, {required bool saving}) {
    if (saving) {
      _saving.add(write);
    } else {
      _saving.remove(write);
    }
    state = state.copyWith(
      savingBusinessHours: _saving.contains(_Write.businessHours),
      savingClosedDays: _saving.contains(_Write.closedDays),
      savingBookingRules: _saving.contains(_Write.bookingRules),
    );
  }

  /// 変更にかかる予約を [count] で数え、1 件以上なら [confirm] で確かめてから、
  /// [write] で書き込む（要件 52・53）。処理中と確認を出している間は、[kind] の分だけ
  /// 変える。
  ///
  /// 数え上げは保存の一部なので、失敗したら書き込みの失敗にして、保存しない（失敗の
  /// 記録はサービスが行う）。数え上げや確認の間に画面が閉じて書き込まなかったときは
  /// `null` を返す。
  Future<ScheduleWriteResult?> _writeAfterImpactCheck(
    _Write kind, {
    required Future<int> Function(SettingsImpactService service) count,
    required ConfirmSettingsImpact confirm,
    required String failureMessage,
    required Future<void> Function(
      StoreSettingsRepository repository,
      String storeId,
    )
    write,
  }) async {
    // 数える間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final service = ref.read(settingsImpactServiceProvider);
    final logger = _logger;
    _setSaving(kind, saving: true);
    final int affected;
    try {
      affected = await count(service);
    } on WriteException catch (error) {
      if (ref.mounted) _setSaving(kind, saving: false);
      return ScheduleWriteFailed(error);
    }
    if (!ref.mounted) return null;
    if (affected > 0) {
      // 確認を出している間は、処理中にしない（ボタンの進行表示を出さない）。
      _setSaving(kind, saving: false);
      _confirming.add(kind);
      bool confirmed;
      try {
        confirmed = await confirm(affected);
      } on Object catch (error, stackTrace) {
        // 確認を出せなかったときは、保存しない（確認なしに保存しない）。
        logger.error(
          '設定の変更の確認を出せませんでした',
          error: error,
          stackTrace: stackTrace,
        );
        confirmed = false;
      } finally {
        _confirming.remove(kind);
      }
      if (!ref.mounted) return null;
      if (!confirmed) return const ScheduleWriteDeclined();
    }
    return _writeWhileSaving(
      kind,
      failureMessage: failureMessage,
      write: write,
    );
  }

  /// [kind] を処理中にして [write] で書き込み、結果を返す。失敗は記録する。
  Future<ScheduleWriteResult> _writeWhileSaving(
    _Write kind, {
    required String failureMessage,
    required Future<void> Function(
      StoreSettingsRepository repository,
      String storeId,
    )
    write,
  }) async {
    // 書き込みの間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
    final repository = ref.read(storeSettingsRepositoryProvider);
    final storeId = ref.read(storeIdProvider);
    _setSaving(kind, saving: true);
    final result = await runWriteForState(
      logger: _logger,
      failureMessage: failureMessage,
      write: () => write(repository, storeId),
    );
    if (ref.mounted) _setSaving(kind, saving: false);
    return switch (result) {
      AsyncError(:final error) => ScheduleWriteFailed(error),
      _ => const ScheduleWriteSucceeded(),
    };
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
}
