import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:reservation_app/core/async/section_async.dart';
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
import 'package:reservation_app/features/store_settings/domain/schedule_changes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'schedule_view_model.freezed.dart';
part 'schedule_view_model.g.dart';

/// 営業時間・予約枠の画面（`SchedulePage`）に出す値。
///
/// 読み込み中・失敗・再試行は、今と同じく部分ごと（営業時間・予約の決まり・休業日）に
/// 出すので、部分ごとに [AsyncValue] を持つ（#202 要件 2）。営業時間と予約の決まりは、
/// 画面の今の値（保存済みの値に、変えた項目を当てたもの。#281 技術的な決定 3）を出す。
@freezed
abstract class ScheduleUiState with _$ScheduleUiState {
  const factory ScheduleUiState({
    /// 営業時間の読み込みの状態（読み込み中・失敗の表示に使う）。画面の今の値は
    /// [businessHoursDraft]。
    required AsyncValue<BusinessHours> businessHours,

    /// 予約の決まりの設定（予約枠の間隔を含む。#112）の、画面の今の値。
    required AsyncValue<BookingRules> bookingRules,

    /// 休業日の欄の「今日」（日本時間）。一覧には、この日以降の休業日を出す。
    /// 今年でない日は、年を付けて出す。
    required JstDate today,

    /// [today] 以降の休業日（日付の順）の、画面の今の値（保存済みの休業日に、足した日・
    /// 外した日を当てたもの。#281 要件 5）。
    required AsyncValue<List<JstDate>> closedDates,

    /// 画面の今の営業時間（曜日ごとの欄に出す）。最初の読み込みまでは `null`。
    BusinessHours? businessHoursDraft,

    /// 保存済みの値から変えた項目があるか（#281 要件 9）。
    @Default(false) bool hasChanges,

    /// 「保存する」を押せるか（#281 要件 3）。変えた項目があり、営業時間の形が合い
    /// （[BusinessHours.canSave]）、3 つとも読めているとき。処理中かどうかは [saving]。
    @Default(false) bool canSave,

    /// 保存の処理中か（件数の数え上げを含む。確認を出している間は含まない。#281 技術的な
    /// 決定 2）。処理中は、編集の操作をすべて押せなくする（要件 15）。
    @Default(false) bool saving,
  }) = _ScheduleUiState;
}

/// 変更にかかる予約が [count] 件あるときに、保存するかを確かめる（要件 53）。
/// 保存するなら `true`。画面が、確認のダイアログを出して答える（#202 要件 13）。
typedef ConfirmSettingsImpact = Future<bool> Function(int count);

/// 「保存する」の結果（#202 要件 14）。画面は、これを見て、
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

/// 営業時間・予約枠の ViewModel（#202 要件 1〜3・23、#281）。表示する値
/// （[ScheduleUiState]）と、画面から呼ぶ操作を持つ。
///
/// [page] は、開いた画面ごとに違う値（画面の `State` が作る）。閉じるアニメーションの
/// 間にもう一度開いても、前の画面の編集を引き継がないようにするため
/// （#271。`ProfileEditViewModel` と同じ形）。
///
/// - 営業時間・予約の決まり・休業日は、編集しても画面の値を変えるだけで、「保存する」
///   （[save]）で、変えた項目だけを 1 回のトランザクションでまとめて保存する
///   （#281 要件 1・2・12）。
/// - 処理中は 1 つにまとめ、どれかの処理中は、ほかの保存も編集もしない（#281 技術的な
///   決定 2）。
/// - 保存の間に画面を離れると、この ViewModel は破棄されて状態は残らないので、失敗の
///   表示は、操作が返した結果で行う（#87 要件 36）。何もしなかったときは `null` を返す。
/// - ほかの端末で保存された設定が届いたら、変えていない項目は届いた値にし、変えた項目は
///   編集のままにする（#281 要件 10）。
/// - 開いたまま日本時間の日付が変わったら、休業日の欄の「今日」を求め直す（過ぎた日を
///   一覧と日付の選択に残さない。#202 要件 18）。アプリが前面に戻ったときも、日付が
///   変わっていれば求め直す（[refreshIfDayChanged]、#274）。編集は消さない（今日より前に
///   なった休業日の変更だけを外す。#281 要件 7・8）。
@riverpod
class ScheduleViewModel extends _$ScheduleViewModel {
  // 操作で変わる値は、フィールドに持ち、build が走り直すたびに表示する値に入れ直す
  // （#202 技術的な決定 7、#281 技術的な決定 3）。build が watch している設定が更新
  // されても、編集・処理中の表示・二度押しの止めが消えないようにするため。

  /// 変えた項目。
  var _changes = const ScheduleChanges();

  /// 保存済みとして扱う営業時間（決まっていない曜日を定休日で埋めたもの）・予約の決まり。
  /// 読み込むまでは `null`。購読の値が届いたときと、保存が成功したときに変える。
  BusinessHours? _savedHours;
  BookingRules? _savedRules;

  /// 購読から最後に届いた値。これと違う値が届いたときだけ、[_savedHours]・
  /// [_savedRules] を置き換える（保存の成功のあと、書いた値を保存済みとして扱い、
  /// 購読の新しい値が届くまでの間に古い値に戻さないため。#281 要件 14）。
  BusinessHours? _receivedHours;
  BookingRules? _receivedRules;

  /// 保存済みとして扱う、今日以降の休業日（[_savedHours] と同じ）。
  Set<JstDate>? _savedClosed;

  /// 購読から最後に届いた休業日と、その一覧の今日（[_receivedHours] と同じ）。一覧は
  /// 届くたびに別の `List` になるので、集合で比べる。
  ({JstDate today, Set<JstDate> dates})? _receivedClosed;

  /// build で watch した値（表示する値を作り直すときに使う）。
  late AsyncValue<BusinessHours> _hoursValue;
  late AsyncValue<BookingRules> _rulesValue;
  late AsyncValue<List<JstDate>> _closedValue;
  late JstDate _today;

  /// 保存の処理中か。
  var _saving = false;

  /// 予約への影響の確認を出している間か。二度押しを防ぐ（処理中には入れない。
  /// 確認を出している間は、ボタンの進行表示を出さないため）。
  var _confirming = false;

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
    // 含む古い一覧は出し続けない）。その間は「保存する」を押せない（#281 要件 3）。
    final now = _clock.now();
    _today = JstDate.fromInstant(now);
    _dropPastClosedDates();
    _dayChange.schedule(now: now);
    _hoursValue = ref.watch(businessHoursProvider);
    _rulesValue = ref.watch(bookingRulesProvider);
    _closedValue = ref.watch(upcomingClosedDatesProvider(_today));
    if (sectionShowsData(_hoursValue)) _receiveHours(_hoursValue.requireValue);
    if (sectionShowsData(_rulesValue)) _receiveRules(_rulesValue.requireValue);
    if (sectionShowsData(_closedValue)) {
      _receiveClosed(_closedValue.requireValue.toSet());
    }
    return _derive();
  }

  /// 表示する値を、今のフィールドから作る（build と操作で同じにする）。
  ScheduleUiState _derive() {
    final savedHours = _savedHours;
    final savedRules = _savedRules;
    final hours = savedHours == null
        ? null
        : _changes.applyToBusinessHours(savedHours);
    final hasChanges = !_changes.isEmpty;
    final loaded =
        sectionShowsData(_hoursValue) &&
        sectionShowsData(_rulesValue) &&
        sectionShowsData(_closedValue);
    return ScheduleUiState(
      businessHours: _hoursValue,
      businessHoursDraft: hours,
      bookingRules: sectionAsync(
        _rulesValue,
        (rules) => _changes.applyToBookingRules(savedRules ?? rules),
      ),
      today: _today,
      closedDates: sectionAsync(
        _closedValue,
        (dates) => sortedClosedDates(
          {...(_savedClosed ?? dates), ..._changes.addedClosedDates}
            ..removeAll(_changes.removedClosedDates),
        ),
      ),
      hasChanges: hasChanges,
      canSave: hasChanges && loaded && (hours?.canSave ?? false),
      saving: _saving,
    );
  }

  /// 今日より前になった足した日・外した日を、変えた項目から外す（開いたまま 0 時を
  /// またいだとき。一覧にも出さず、保存もしない。#281 要件 7）。
  void _dropPastClosedDates() =>
      _changes = _changes.withoutClosedDatesBefore(_today);

  /// 購読から営業時間 [hours] が届いた。前と違う値なら、保存済みの値にし、届いた値と
  /// 同じになった曜日を、変えた項目から外す（#281 要件 10）。
  void _receiveHours(BusinessHours hours) {
    if (hours == _receivedHours) return;
    _receivedHours = hours;
    final saved = BusinessHours.editable(hours);
    _savedHours = saved;
    _changes = _changes.copyWith(
      days: {
        for (final MapEntry(key: weekday, value: day) in _changes.days.entries)
          if (!_sameDay(day, saved.byWeekday[weekday])) weekday: day,
      },
    );
  }

  /// 曜日の営業時間 [day] が、保存済みの [saved] と同じか（定休日どうしは、時刻に関係なく
  /// 同じ）。
  static bool _sameDay(DayHours day, DayHours? saved) =>
      saved != null && day.sameAs(saved);

  /// 購読から予約の決まり [rules] が届いた（営業時間と同じ）。
  void _receiveRules(BookingRules rules) {
    if (rules == _receivedRules) return;
    _receivedRules = rules;
    _savedRules = rules;
    _changes = _changes.copyWith(
      ruleFields: {
        for (final field in _changes.ruleFields)
          if (!field.same(_changes.ruleValues, rules)) field,
      },
    );
  }

  /// 購読から今日以降の休業日 [dates] が届いた（営業時間と同じ）。足した日が保存済みに
  /// なった・外した日が保存済みでなくなったら、その日を変えた項目から外す。
  void _receiveClosed(Set<JstDate> dates) {
    final received = _receivedClosed;
    if (received != null &&
        received.today == _today &&
        received.dates.length == dates.length &&
        received.dates.containsAll(dates)) {
      return;
    }
    _receivedClosed = (today: _today, dates: dates);
    _savedClosed = dates;
    _changes = _changes.copyWith(
      addedClosedDates: _changes.addedClosedDates.difference(dates),
      removedClosedDates: _changes.removedClosedDates.intersection(dates),
    );
  }

  /// 曜日 [weekday] の営業時間の欄が [hours] に変わった（画面の値だけを変える）。
  /// 保存済みの値に戻したら、変えた項目から外す。読み込む前・処理中は何もしない。
  void editDay(int weekday, DayHours hours) {
    final saved = _savedHours;
    if (saved == null || _busy) return;
    _changes = _sameDay(hours, saved.byWeekday[weekday])
        ? _changes.copyWith(days: {..._changes.days}..remove(weekday))
        : _changes.withDay(weekday, hours);
    state = _derive();
  }

  /// 予約の決まりを、画面の今の値に [change] を当てた値に変える（予約枠の間隔の
  /// 切り替えと、予約の決まりの行のシートで選んだとき。画面の値だけを変える。
  /// #281 要件 1、技術的な決定 7）。
  ///
  /// [change] は、選んだ項目だけを変える。値が変わった項目だけを変えた項目にし、
  /// 保存済みの値に戻したら外す。読み込む前・処理中は何もしない。
  void editBookingRules(BookingRules Function(BookingRules rules) change) {
    final saved = _savedRules;
    if (saved == null || _busy || !sectionShowsData(_rulesValue)) return;
    final current = _changes.applyToBookingRules(saved);
    final next = change(current);
    var changes = _changes;
    for (final field in BookingRuleField.values) {
      if (field.same(current, next)) continue;
      changes = field.same(next, saved)
          ? changes.copyWith(ruleFields: {...changes.ruleFields}..remove(field))
          : changes.withRule(field, next);
    }
    _changes = changes;
    state = _derive();
  }

  /// 処理中か、確認を出している間か。
  bool get _busy => _saving || _confirming;

  /// アプリが前面に戻ったときに、画面が呼ぶ（Android では、端末のスリープ中に Timer が
  /// 進まない。#274。お店の画面の #229 と同じ形）。
  ///
  /// 日本時間の日付が変わっていたら、タイマーを待たずに「今日」を求め直す
  /// （[_onDayChange]。編集は消さない）。変わっていなければ、表示はそのままにし、
  /// 次の 0:00 のタイマーだけを今の時刻で仕掛け直す（スリープの間の遅れを残さない）。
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

  /// 営業時間・予約の決まり・休業日の変えた項目を、1 回のトランザクションでまとめて
  /// 保存する（「保存する」。#281 要件 2・11〜14）。押せないとき
  /// （[ScheduleUiState.canSave]）と、処理中・確認中の二度目は何もしない。確認で「戻る」
  /// なら保存せず、編集はそのまま残す。
  ///
  /// 保存の前に、保存済みの設定に、変えた曜日と足した・外した休業日をまとめて当てた
  /// ときに、新しく営業時間の外・定休日・休業日にかかる予約済みの予約を
  /// [SettingsImpactService] で数え、1 件以上なら [confirm] で 1 回だけ確かめる
  /// （要件 53）。予約の決まりの変更と、休業日を外すことだけでは数えない（#281 要件 13）。
  ///
  /// 成功したら、書いた値（画面の値）を保存済みの値にし、変えた項目を消す。購読の
  /// 新しい値が届いたら、それで置き換える（#281 要件 14）。
  ///
  /// 書かなかったとき（押せない・処理中・変更が今日より前になった休業日だけ・
  /// 書き込む前に画面が閉じた）は `null` を返す。
  Future<ScheduleWriteResult?> save({
    required ConfirmSettingsImpact confirm,
  }) async {
    // 二度押しは、ここで止める（#202 要件 15）。
    if (_busy || !state.canSave) return null;
    // 保存する時点の時計で今日を求め、今日より前の休業日の変更は、数えず書かない
    // （0 時のタイマーは遅れることがある。#281 要件 7）。
    final today = JstDate.fromInstant(_clock.now());
    final changes = _changes.withoutClosedDatesBefore(today);
    if (changes.isEmpty) {
      // 変更が過去になった休業日だけなら、書かずに、タイマーを待たずに今日を求め直す
      // （変えた項目から外れ、押せなくなる）。
      refreshIfDayChanged();
      return null;
    }
    final result = await _writeAfterImpactCheck(
      count: changes.days.isEmpty && changes.addedClosedDates.isEmpty
          ? null
          : (service) => service.countAffectedBySchedule(changes),
      confirm: confirm,
      failureMessage: '営業時間・予約枠の設定を保存できませんでした',
      write: (repository, storeId) => repository.saveSchedule(
        storeId: storeId,
        changes: changes,
        today: today,
      ),
    );
    if (result is ScheduleWriteSucceeded && ref.mounted) _markSaved(changes);
    return result;
  }

  /// 保存した変えた項目 [changes] を、保存済みの値に当てて、変えた項目から消す。
  void _markSaved(ScheduleChanges changes) {
    if (_savedHours case final hours? when changes.days.isNotEmpty) {
      _savedHours = changes.applyToBusinessHours(hours);
    }
    if (_savedRules case final rules? when changes.ruleFields.isNotEmpty) {
      _savedRules = changes.applyToBookingRules(rules);
    }
    if (_savedClosed case final dates?) {
      // 保存の間に 0 時を回っていたら、昨日になった日は、今日以降の一覧に戻さない
      // （届く一覧は同じ値として読み飛ばすので、ここで外す。#281 要件 7）。
      final closed = changes.withoutClosedDatesBefore(_today);
      _savedClosed = {...dates, ...closed.addedClosedDates}
        ..removeAll(closed.removedClosedDates);
    }
    _changes = const ScheduleChanges();
    state = _derive();
  }

  /// [date] を休業日に足す（画面の値だけを変える。#281 要件 1・6）。外して保存して
  /// いない日なら、外したことを取り消す。保存済みの休業日なら、何も変えない。過去の日
  /// （要件 50）と、一覧を読めていないとき・処理中は何もしない。
  void addClosedDate(JstDate date) {
    if (_busy || !sectionShowsData(_closedValue)) return;
    // 足す時点の時計で今日を求める（開いたまま 0 時をまたいでも、前日を足さない）。
    if (!canAddClosedDate(date, today: JstDate.fromInstant(_clock.now()))) {
      return;
    }
    final removed = _changes.removedClosedDates;
    if (removed.contains(date)) {
      _changes = _changes.copyWith(
        removedClosedDates: {...removed}..remove(date),
      );
    } else if (!(_savedClosed?.contains(date) ?? false)) {
      _changes = _changes.copyWith(
        addedClosedDates: {..._changes.addedClosedDates, date},
      );
    }
    state = _derive();
  }

  /// [date] を休業日から外す（画面の値だけを変える。#281 要件 1・6）。足して保存して
  /// いない日なら、足す前に戻す。一覧を読めていないとき・処理中は何もしない。
  void removeClosedDate(JstDate date) {
    if (_busy || !sectionShowsData(_closedValue)) return;
    final added = _changes.addedClosedDates;
    _changes = added.contains(date)
        ? _changes.copyWith(addedClosedDates: {...added}..remove(date))
        : _changes.copyWith(
            removedClosedDates: {..._changes.removedClosedDates, date},
          );
    state = _derive();
  }

  /// 処理中を変え、表示する値に入れ直す。
  void _setSaving({required bool saving}) {
    _saving = saving;
    state = _derive();
  }

  /// 変更にかかる予約を [count] で数え、1 件以上なら [confirm] で確かめてから、
  /// [write] で書き込む（要件 52・53）。[count] が `null` なら、数えずに書き込む。
  ///
  /// 数え上げは保存の一部なので、失敗したら書き込みの失敗にして、保存しない（失敗の
  /// 記録はサービスが行う）。数え上げや確認の間に画面が閉じて書き込まなかったときは
  /// `null` を返す。
  Future<ScheduleWriteResult?> _writeAfterImpactCheck({
    required Future<int> Function(SettingsImpactService service)? count,
    required ConfirmSettingsImpact confirm,
    required String failureMessage,
    required Future<void> Function(
      StoreSettingsRepository repository,
      String storeId,
    )
    write,
  }) async {
    if (count != null) {
      // 数える間に画面が閉じて、ViewModel が破棄されることがあるので、先に取り出しておく。
      final service = ref.read(settingsImpactServiceProvider);
      final logger = _logger;
      _setSaving(saving: true);
      final int affected;
      try {
        affected = await count(service);
      } on WriteException catch (error) {
        if (ref.mounted) _setSaving(saving: false);
        return ScheduleWriteFailed(error);
      }
      if (!ref.mounted) return null;
      if (affected > 0) {
        // 確認を出している間は、処理中にしない（ボタンの進行表示を出さない）。
        _setSaving(saving: false);
        _confirming = true;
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
          _confirming = false;
        }
        if (!ref.mounted) return null;
        if (!confirmed) return const ScheduleWriteDeclined();
      }
    }
    return _writeWhileSaving(failureMessage: failureMessage, write: write);
  }

  /// 処理中にして [write] で書き込み、結果を返す。失敗は記録する。
  Future<ScheduleWriteResult> _writeWhileSaving({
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
    _setSaving(saving: true);
    final result = await runWriteForState(
      logger: _logger,
      failureMessage: failureMessage,
      write: () => write(repository, storeId),
    );
    if (ref.mounted) _setSaving(saving: false);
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
